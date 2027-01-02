package com.qrorder.payment.application;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.qrorder.ordering.domain.Order;
import com.qrorder.ordering.domain.OrderStatus;
import com.qrorder.ordering.domain.OrderType;
import com.qrorder.ordering.domain.event.OrderPaidEvent;
import com.qrorder.ordering.infrastructure.OrderRepository;
import com.qrorder.outlet.domain.Outlet;
import com.qrorder.payment.api.dto.CreatePaymentRequest;
import com.qrorder.payment.api.dto.PaymentResponse;
import com.qrorder.payment.api.dto.PaymentWebhookRequest;
import com.qrorder.payment.domain.Payment;
import com.qrorder.payment.domain.QrisPayment;
import com.qrorder.payment.infrastructure.QrisGateway;
import com.qrorder.payment.domain.PaymentProvider;
import com.qrorder.payment.domain.PaymentStatus;
import com.qrorder.payment.infrastructure.PaymentRepository;
import com.qrorder.shared.error.BadRequestException;
import com.qrorder.shared.outbox.OutboxEvent;
import com.qrorder.shared.outbox.OutboxEventRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.Spy;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.context.ApplicationEventPublisher;

import java.util.Optional;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@ExtendWith(MockitoExtension.class)
class PaymentServiceTest {

    @Mock
    private PaymentRepository paymentRepository;

    @Mock
    private OrderRepository orderRepository;

    @Mock
    private OutboxEventRepository outboxEventRepository;

    @Mock
    private ApplicationEventPublisher eventPublisher;

    @Mock
    private com.qrorder.ordering.infrastructure.DailyCounterRepository dailyCounterRepository;

    @Mock
    private com.qrorder.shared.metrics.OrderMetricsService orderMetricsService;

    @Spy
    private ObjectMapper objectMapper = new ObjectMapper();

    @Mock QrisGateway gateway;

    private QrisPayment pending(Order target, String reference) {
        QrisPayment payment = new QrisPayment(target, PaymentProvider.MIDTRANS, reference,
                target.getTotal(), java.time.Instant.now().plusSeconds(60), null, null, null);
        when(paymentRepository.orderForReference(reference)).thenReturn(Optional.of(target.getId()));
        when(orderRepository.lockForPayment(target.getId())).thenReturn(Optional.of(target));
        when(paymentRepository.findByReference(reference)).thenReturn(Optional.of(payment));
        return payment;
    }

    @InjectMocks
    private PaymentServiceImpl paymentService;

    private Outlet outlet;
    private Order order;

    @BeforeEach
    void setUp() {
        outlet = new Outlet("Outlet 1", "Jl. Test", "Asia/Jakarta");
        outlet.setId(1L);

        order = new Order(outlet, OrderType.DINE_IN, "12", null);
        order.addLine(1L, "Mie Gacoan", 15_000L, 2, null);
        order.calculateTotals(1000, 500);
    }

    @Test
    @DisplayName("createPayment: Successfully creates QRIS payment for pending order")
    void createPaymentSuccess() {
        when(orderRepository.lockForPayment(order.getId())).thenReturn(Optional.of(order));
        when(gateway.enabled()).thenReturn(true);
        String image = "https://api.midtrans.com/v2/qris/transaction/qr-code";
        when(gateway.charge(anyString(), eq(order.getTotal()))).thenReturn(image);
        when(paymentRepository.saveAndFlush(any(Payment.class))).thenAnswer(invocation -> invocation.getArgument(0));

        PaymentResponse response = paymentService.createPayment(order.getId(), new CreatePaymentRequest(PaymentProvider.MIDTRANS));

        assertNotNull(response);
        assertEquals(order.getId(), response.orderId());
        assertEquals(PaymentProvider.MIDTRANS, response.provider());
        assertEquals(PaymentStatus.PENDING, response.status());
        assertNotNull(response.reference());
        assertEquals(image, response.qrImageUrl());
        assertEquals("QR-" + order.getId().toString().replace("-", ""), response.reference());

        verify(paymentRepository, times(1)).saveAndFlush(any(Payment.class));
    }

    @Test
    void pendingQrIsReusedWithoutAnotherCharge() {
        when(orderRepository.lockForPayment(order.getId())).thenReturn(Optional.of(order));
        when(gateway.enabled()).thenReturn(true);
        String image = "https://api.midtrans.com/v2/qris/transaction/qr-code";
        var qr = new QrisPayment(order, PaymentProvider.MIDTRANS, "QR-live", order.getTotal(),
                java.time.Instant.now().plusSeconds(60), null, image, null);
        when(paymentRepository.findFirstByOrderIdAndStatusOrderByIdAsc(order.getId(), PaymentStatus.PENDING))
                .thenReturn(Optional.of(qr));
        when(gateway.acceptsImage(image)).thenReturn(true);
        var response = paymentService.createPayment(order.getId(), new CreatePaymentRequest(PaymentProvider.MIDTRANS));
        assertEquals(qr.getReference(), response.reference());
        verify(gateway, never()).charge(anyString(), anyLong());
    }

    @Test
    @DisplayName("createPayment: Throws BadRequestException when order is already PAID")
    void createPaymentAlreadyPaidThrows() {
        when(gateway.enabled()).thenReturn(true);
        order.transitionTo(OrderStatus.PAID, "TEST");
        when(orderRepository.lockForPayment(order.getId())).thenReturn(Optional.of(order));

        assertThrows(BadRequestException.class, () ->
                paymentService.createPayment(order.getId(), new CreatePaymentRequest(PaymentProvider.MIDTRANS))
        );
        verify(paymentRepository, never()).save(any());
    }

    @Test
    @DisplayName("processWebhook: Successfully marks payment PAID, transitions order, saves outbox, and publishes event")
    void processWebhookSettlementSuccess() {
        Payment payment = pending(order, "REF-12345");

        PaymentWebhookRequest webhookRequest = new PaymentWebhookRequest("REF-12345", "200", String.valueOf(payment.getAmount()), "signature");

        if (payment.getStatus() == PaymentStatus.PENDING) {
            when(gateway.status(payment.getReference(), payment.getAmount())).thenReturn(QrisGateway.Result.SETTLED);
        }
        paymentService.processWebhook(webhookRequest);

        assertEquals(PaymentStatus.PAID, payment.getStatus());
        assertEquals(OrderStatus.PAID, order.getStatus());

        verify(paymentRepository, times(1)).save(payment);
        verify(orderRepository, times(1)).save(order);
        verify(outboxEventRepository, times(1)).save(any(OutboxEvent.class));
        verify(eventPublisher, times(1)).publishEvent(any(OrderPaidEvent.class));
    }

    @Test
    @DisplayName("processWebhook: Idempotent - ignores duplicate callback when already PAID")
    void processWebhookDuplicateIgnored() {
        Payment payment = pending(order, "REF-12345");
        payment.markPaid("{}");

        PaymentWebhookRequest webhookRequest = new PaymentWebhookRequest("REF-12345", "200", String.valueOf(payment.getAmount()), "signature");

        if (payment.getStatus() == PaymentStatus.PENDING) {
            when(gateway.status(payment.getReference(), payment.getAmount())).thenReturn(QrisGateway.Result.SETTLED);
        }
        paymentService.processWebhook(webhookRequest);

        // Should not transition or publish again
        verify(paymentRepository, never()).save(payment);
        verify(eventPublisher, never()).publishEvent(any());
    }

    @Test
    @DisplayName("processWebhook: Assigns queue number to TAKE_AWAY order upon payment settlement")
    void processWebhookTakeawayAssignsQueueNumber() {
        Order takeawayOrder = new Order(outlet, OrderType.TAKE_AWAY, null, "Siti");
        takeawayOrder.addLine(1L, "Mie Pedas", 15_000L, 1, null);
        takeawayOrder.calculateTotals(1000, 500);

        Payment payment = pending(takeawayOrder, "REF-TAKEAWAY-1");

        com.qrorder.ordering.domain.DailyCounter counter = new com.qrorder.ordering.domain.DailyCounter(outlet.getId(), java.time.LocalDate.now());
        when(dailyCounterRepository.findByOutletIdAndCounterDateWithLock(eq(outlet.getId()), any(java.time.LocalDate.class)))
                .thenReturn(Optional.of(counter));

        PaymentWebhookRequest webhookRequest = new PaymentWebhookRequest("REF-TAKEAWAY-1", "200", String.valueOf(payment.getAmount()), "signature");
        if (payment.getStatus() == PaymentStatus.PENDING) {
            when(gateway.status(payment.getReference(), payment.getAmount())).thenReturn(QrisGateway.Result.SETTLED);
        }
        paymentService.processWebhook(webhookRequest);

        assertEquals(OrderStatus.PAID, takeawayOrder.getStatus());
        assertEquals(1, takeawayOrder.getQueueNumber());
        verify(dailyCounterRepository, times(1)).save(counter);
    }

    @Test
    @DisplayName("payWithCash: successfully processes cash and calculates change")
    void payWithCashSuccess() {
        when(orderRepository.lockForPayment(order.getId())).thenReturn(Optional.of(order));
        when(paymentRepository.save(any())).thenAnswer(invocation -> invocation.getArgument(0));

        com.qrorder.payment.api.dto.PayCashRequest request = new com.qrorder.payment.api.dto.PayCashRequest(10L, 50_000L);
        PaymentResponse response = paymentService.payWithCash(order.getId(), request);

        assertNotNull(response);
        assertEquals(OrderStatus.PAID, order.getStatus());
        assertEquals(order.getTotal(), response.amount());
        verify(paymentRepository, times(1)).save(any(com.qrorder.payment.domain.CashPayment.class));
        verify(eventPublisher, times(1)).publishEvent(any(Object.class));
    }

    @Test
    @DisplayName("payWithCash: throws BadRequestException when tendered amount is insufficient")
    void payWithCashInsufficientThrowsException() {
        when(orderRepository.lockForPayment(order.getId())).thenReturn(Optional.of(order));

        com.qrorder.payment.api.dto.PayCashRequest request = new com.qrorder.payment.api.dto.PayCashRequest(10L, 20_000L);
        assertThrows(BadRequestException.class, () -> paymentService.payWithCash(order.getId(), request));
    }

    @Test
    @DisplayName("payWithEdc: successfully processes EDC card payment")
    void payWithEdcSuccess() {
        when(orderRepository.lockForPayment(order.getId())).thenReturn(Optional.of(order));
        when(paymentRepository.save(any())).thenAnswer(invocation -> invocation.getArgument(0));

        com.qrorder.payment.api.dto.PayEdcRequest request = new com.qrorder.payment.api.dto.PayEdcRequest(
                "BCA", "APPR-1234", "5210-XXXX-XXXX-1234", "DEBIT"
        );
        PaymentResponse response = paymentService.payWithEdc(order.getId(), request);

        assertNotNull(response);
        assertEquals(OrderStatus.PAID, order.getStatus());
        verify(paymentRepository, times(1)).save(any(com.qrorder.payment.domain.EdcCardPayment.class));
        verify(eventPublisher, times(1)).publishEvent(any(Object.class));
    }
    @Test
    void providerExpiryCancelsAnUnpaidOrderWithoutDispatchingToKitchen() {
        QrisPayment payment = pending(order, "QR-expired");
        when(gateway.status("QR-expired", order.getTotal())).thenReturn(QrisGateway.Result.EXPIRED);
        paymentService.reconcile("QR-expired");
        assertEquals(OrderStatus.CANCELLED, order.getStatus());
        assertEquals(PaymentStatus.EXPIRED, payment.getStatus());
        verifyNoInteractions(outboxEventRepository);
    }

    @Test
    void lateExpiryNeverCancelsPaidOrder() {
        QrisPayment payment = pending(order, "QR-old");
        order.transitionTo(OrderStatus.PAID, "CASHIER");
        when(gateway.status("QR-old", order.getTotal())).thenReturn(QrisGateway.Result.EXPIRED);
        paymentService.reconcile("QR-old");
        assertEquals(OrderStatus.PAID, order.getStatus());
        assertEquals(PaymentStatus.EXPIRED, payment.getStatus());
        verifyNoInteractions(eventPublisher, outboxEventRepository);
    }

    @Test
    void counterRejectsUnresolvedProviderPayment() {
        when(orderRepository.lockForPayment(order.getId())).thenReturn(Optional.of(order));
        when(paymentRepository.existsByOrderIdAndStatus(order.getId(), PaymentStatus.PENDING)).thenReturn(true);
        assertThrows(BadRequestException.class, () -> paymentService.payWithCash(order.getId(),
                new com.qrorder.payment.api.dto.PayCashRequest(3L, 50000L)));
        assertEquals(OrderStatus.PENDING_PAYMENT, order.getStatus());
        verifyNoInteractions(eventPublisher, outboxEventRepository);
    }

    @Test
    void mismatchedAmountCannotSettle() {
        pending(order, "QR-wrong");
        assertThrows(BadRequestException.class, () -> paymentService.processWebhook(
                new PaymentWebhookRequest("QR-wrong", "200", "1.00", "signature")));
        assertEquals(OrderStatus.PENDING_PAYMENT, order.getStatus());
        verify(gateway, never()).status(any(), anyLong());
    }

    @Test
    void disabledQrisCannotCreatePayment() {
        assertThrows(BadRequestException.class, () -> paymentService.createPayment(order.getId(),
                new CreatePaymentRequest(PaymentProvider.MIDTRANS)));
        verify(gateway, never()).charge(anyString(), anyLong());
        verifyNoInteractions(paymentRepository, orderRepository);
    }
}
