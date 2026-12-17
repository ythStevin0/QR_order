package com.qrorder.payment.application;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.qrorder.ordering.domain.*;
import com.qrorder.ordering.domain.event.OrderPaidEvent;
import com.qrorder.ordering.infrastructure.DailyCounterRepository;
import com.qrorder.ordering.infrastructure.OrderRepository;
import com.qrorder.payment.api.dto.CreatePaymentRequest;
import com.qrorder.payment.api.dto.PayCashRequest;
import com.qrorder.payment.api.dto.PayEdcRequest;
import com.qrorder.payment.api.dto.PaymentResponse;
import com.qrorder.payment.api.dto.PaymentWebhookRequest;
import com.qrorder.payment.domain.*;
import com.qrorder.payment.infrastructure.PaymentRepository;
import com.qrorder.shared.error.BadRequestException;
import com.qrorder.shared.error.ResourceNotFoundException;
import com.qrorder.shared.metrics.OrderMetricsService;
import com.qrorder.shared.outbox.OutboxEvent;
import com.qrorder.shared.outbox.OutboxEventRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import com.qrorder.payment.infrastructure.QrisGateway;
import com.qrorder.payment.infrastructure.QrisGateway.Result;
import org.springframework.security.access.AccessDeniedException;
import java.math.BigDecimal;
import java.time.ZoneId;
import java.util.UUID;

@Service
public class PaymentServiceImpl implements PaymentService {

    private static final Logger log = LoggerFactory.getLogger(PaymentServiceImpl.class);

    private final PaymentRepository paymentRepository;
    private final OrderRepository orderRepository;
    private final OutboxEventRepository outboxEventRepository;
    private final ApplicationEventPublisher eventPublisher;
    private final ObjectMapper objectMapper;
    private final DailyCounterRepository dailyCounterRepository;
    private final OrderMetricsService orderMetricsService;

    private final QrisGateway gateway;

    public PaymentServiceImpl(QrisGateway gateway, PaymentRepository paymentRepository,
                              OrderRepository orderRepository,
                              OutboxEventRepository outboxEventRepository,
                              ApplicationEventPublisher eventPublisher,
                              ObjectMapper objectMapper,
                              DailyCounterRepository dailyCounterRepository,
                              OrderMetricsService orderMetricsService) {
        this.gateway = gateway;
        this.paymentRepository = paymentRepository;
        this.orderRepository = orderRepository;
        this.outboxEventRepository = outboxEventRepository;
        this.eventPublisher = eventPublisher;
        this.objectMapper = objectMapper;
        this.dailyCounterRepository = dailyCounterRepository;
        this.orderMetricsService = orderMetricsService;
    }

    private Order lockOrder(UUID id) {
        return orderRepository.lockForPayment(id)
                .orElseThrow(() -> new ResourceNotFoundException("Order not found"));
    }

    // Keep the pending payment if the provider may have accepted a timed-out charge.
    // Never open a second payment while its outcome is unknown.
    @Override
    @Transactional(noRollbackFor = QrisGateway.Unavailable.class)
    public PaymentResponse createPayment(UUID orderId, CreatePaymentRequest request) {
        Order order = lockOrder(orderId);
        if (request.provider() != PaymentProvider.MIDTRANS || order.getStatus() != OrderStatus.PENDING_PAYMENT) {
            throw new BadRequestException("QRIS unavailable for this order or provider");
        }
        for (Payment pending : paymentRepository.findByOrderIdAndStatus(orderId, PaymentStatus.PENDING)) {
            if (pending instanceof QrisPayment qr && qr.getExpiresAt() != null &&
                    Instant.now().isBefore(qr.getExpiresAt()) &&
                    ((gateway.local() && qr.getReference().startsWith("DEMO-")) ||
                    (!gateway.local() && qr.getReference().startsWith("QR-") && qr.getInvoiceUrl() != null))) {
                return PaymentResponse.from(qr, qr.getQrString());
            }
            throw new QrisGateway.Unavailable();
        }

        String reference = (gateway.local() ? "DEMO-" : "QR-") + orderId.toString().replace("-", "");
        Instant expiresAt = Instant.now().plus(15, ChronoUnit.MINUTES);
        String qr = gateway.local() ? "DEMO ONLY " + reference : null;
        QrisPayment payment = new QrisPayment(order, PaymentProvider.MIDTRANS, reference, order.getTotal(),
                expiresAt, qr, null, null);
        paymentRepository.saveAndFlush(payment);
        if (!gateway.local()) payment.setInvoiceUrl(gateway.charge(reference, order.getTotal()));
        return PaymentResponse.from(payment, qr);
    }

    @Override
    @Transactional
    public void simulate(UUID orderId, String reference) {
        if (!gateway.local() || !reference.startsWith("DEMO-")) throw new AccessDeniedException("Unavailable");
        Order order = lockOrder(orderId);
        Payment payment = paymentRepository.findByReference(reference)
                .filter(p -> p instanceof QrisPayment && p.getOrder().getId().equals(orderId))
                .orElseThrow(() -> new AccessDeniedException("Unavailable"));
        if (payment.getExpiresAt() == null || !Instant.now().isBefore(payment.getExpiresAt())) {
            throw new BadRequestException("Payment expired");
        }
        applyResult(order, payment, Result.SETTLED);
    }

    @Override
    @Transactional
    public void processWebhook(PaymentWebhookRequest notification) {
        gateway.authenticate(notification);
        updateFromProvider(notification.reference(), new BigDecimal(notification.grossAmount()));
    }

    @Override
    @Transactional
    public void reconcile(String reference) {
        updateFromProvider(reference, null);
    }

    private void updateFromProvider(String reference, BigDecimal notifiedAmount) {
        UUID id = paymentRepository.orderForReference(reference)
                .orElseThrow(() -> new ResourceNotFoundException("Unknown payment"));
        // All payment paths take the order lock before loading a payment entity.
        Order order = lockOrder(id);
        Payment payment = paymentRepository.findByReference(reference).orElseThrow();
        if (!(payment instanceof QrisPayment) || payment.getProvider() != PaymentProvider.MIDTRANS ||
                payment.getAmount() != order.getTotal() ||
                (notifiedAmount != null && notifiedAmount.compareTo(BigDecimal.valueOf(payment.getAmount())) != 0)) {
            throw new BadRequestException("Payment mismatch");
        }
        if (payment.getStatus() != PaymentStatus.PENDING) return;
        if (gateway.local()) {
            if (notifiedAmount == null && reference.startsWith("DEMO-") &&
                    !payment.getExpiresAt().isAfter(Instant.now())) {
                applyResult(order, payment, Result.EXPIRED);
            }
            return;
        }
        applyResult(order, payment, gateway.status(reference, payment.getAmount()));
    }

    private void applyResult(Order order, Payment payment, Result result) {
        if (payment.getStatus() != PaymentStatus.PENDING || result == Result.PENDING) return;
        if (order.getStatus() != OrderStatus.PENDING_PAYMENT) {
            if (result == Result.EXPIRED) payment.markExpired();
            else log.error("Unexpected QRIS settlement requires reconciliation for order {}", order.getId());
            return;
        }
        if (result == Result.SETTLED) {
            payment.markPaid("{\"rawStatus\":\"settlement\"}");
            paymentRepository.save(payment);
            finalizeOrderPayment(order);
        } else {
            payment.markExpired();
            paymentRepository.save(payment);
            if (paymentRepository.findByOrderIdAndStatus(order.getId(), PaymentStatus.PENDING).isEmpty()) {
                order.transitionTo(OrderStatus.CANCELLED, "SYSTEM_TIMEOUT");
                orderRepository.save(order);
                eventPublisher.publishEvent(new com.qrorder.ordering.domain.event.OrderStatusChangedEvent(
                        order.getId(), order.getOutlet().getId(), OrderStatus.PENDING_PAYMENT,
                        OrderStatus.CANCELLED, "SYSTEM_TIMEOUT"));
            }
        }
    }

    private Order counterOrder(UUID id) {
        Order order = lockOrder(id);
        if (order.getStatus() != OrderStatus.PENDING_PAYMENT) {
            throw new BadRequestException("Order cannot accept payment");
        }
        for (Payment pending : paymentRepository.findByOrderIdAndStatus(id, PaymentStatus.PENDING)) {
            if (!gateway.local() || !pending.getReference().startsWith("DEMO-")) {
                throw new BadRequestException("QRIS masih aktif. Tunggu konfirmasi penyedia sebelum menerima pembayaran lain.");
            }
            pending.markExpired();
        }
        return order;
    }

    @Override
    @Transactional
    public PaymentResponse payWithCash(UUID orderId, PayCashRequest request) {
        log.info("Processing cashier cash payment for orderId={} cashierId={}", orderId, request.cashierUserId());

        Order order = counterOrder(orderId);

        if (request.tenderedAmount() < order.getTotal()) {
            throw new BadRequestException("Tendered amount (%d) is less than order total (%d)"
                    .formatted(request.tenderedAmount(), order.getTotal()));
        }

        long changeAmount = request.tenderedAmount() - order.getTotal();
        String reference = "CASH-" + order.getId().toString().substring(0, 8) + "-" + System.currentTimeMillis();

        CashPayment cashPayment = new CashPayment(
                order,
                PaymentProvider.MANUAL,
                reference,
                order.getTotal(),
                request.cashierUserId(),
                request.tenderedAmount(),
                changeAmount
        );
        cashPayment.markPaid("{\"cashierUserId\":" + request.cashierUserId() + "}");
        Payment saved = paymentRepository.save(cashPayment);

        finalizeOrderPayment(order);
        log.info("Cash payment completed [orderId={}, reference={}, change={}]", orderId, reference, changeAmount);

        return PaymentResponse.from(saved);
    }

    @Override
    @Transactional
    public PaymentResponse payWithEdc(UUID orderId, PayEdcRequest request) {
        log.info("Processing EDC payment for orderId={}", orderId);

        Order order = counterOrder(orderId);

        String reference = "EDC-" + order.getId().toString().substring(0, 8) + "-" + System.currentTimeMillis();

        EdcCardPayment edcPayment = new EdcCardPayment(
                order,
                PaymentProvider.MANUAL,
                reference,
                order.getTotal(),
                request.bankName(),
                request.approvalCode(),
                request.maskedCardNumber(),
                request.cardType()
        );
        edcPayment.markPaid("{\"approvalCode\":\"" + request.approvalCode() + "\"}");
        Payment saved = paymentRepository.save(edcPayment);

        finalizeOrderPayment(order);
        log.info("EDC payment completed for orderId={}", orderId);

        return PaymentResponse.from(saved);
    }

    private void finalizeOrderPayment(Order order) {
        order.transitionTo(OrderStatus.PAID, "PAYMENT_CONFIRMED");
        orderMetricsService.recordOrderPaid(order.getOutlet().getId());

        // Assign queue number for TAKE_AWAY orders upon payment (ALUR_SISTEM.md Line 144)
        if (order.getOrderType() == OrderType.TAKE_AWAY && order.getQueueNumber() == null) {
            LocalDate today = LocalDate.now(ZoneId.of(order.getOutlet().getTimezone()));
            dailyCounterRepository.ensureCounter(order.getOutlet().getId(), today);
            DailyCounter counter = dailyCounterRepository.findByOutletIdAndCounterDateWithLock(order.getOutlet().getId(), today)
                    .orElseThrow();
            int queueNumber = counter.incrementAndGet();
            dailyCounterRepository.save(counter);
            order.setQueueNumber(queueNumber);
            log.info("Assigned takeaway queue number {} to orderId={}", queueNumber, order.getId());
        }

        orderRepository.save(order);

        // Record transactional outbox event
        OrderPaidEvent event = new OrderPaidEvent(
                order.getId(),
                order.getOutlet().getId(),
                order.getTotal(),
                order.getOrderType(),
                order.getTableNumber(),
                order.getQueueNumber()
        );

        try {
            String payload = objectMapper.writeValueAsString(event);
            OutboxEvent outbox = new OutboxEvent("OrderPaid", "Order", order.getId().toString(), order.getOutlet().getId(), payload);
            outboxEventRepository.save(outbox);
        } catch (JsonProcessingException e) {
            throw new IllegalStateException("Could not record payment event", e);
        }

        // Publish Spring application event (listened by SSE kitchen stream)
        eventPublisher.publishEvent(event);
        log.info("Order status transitioned to PAID and event published [orderId={}]", order.getId());
    }
}
