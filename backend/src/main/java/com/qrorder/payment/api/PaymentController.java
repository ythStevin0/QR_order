package com.qrorder.payment.api;

import com.qrorder.ordering.api.GuestAccess;
import com.qrorder.ordering.infrastructure.OrderRepository;
import org.springframework.security.access.AccessDeniedException;
import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.domain.StaffRole;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import com.qrorder.payment.api.dto.CreatePaymentRequest;
import com.qrorder.payment.api.dto.PaymentResponse;
import com.qrorder.payment.api.dto.PaymentWebhookRequest;
import com.qrorder.payment.application.PaymentService;
import com.qrorder.shared.dto.WebResponse;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1")
public class PaymentController {

    private final OrderRepository orders;
    private final PaymentService paymentService;

    private final GuestAccess guest;

    public PaymentController(GuestAccess guest, PaymentService paymentService, OrderRepository orders) {
        this.guest = guest;
        this.orders = orders;
        this.paymentService = paymentService;
    }

    @PostMapping("/orders/{orderId}/payment")
    public ResponseEntity<WebResponse<PaymentResponse>> createPayment(
            @PathVariable UUID orderId,
            @RequestHeader(value = GuestAccess.HEADER, required = false) String token,
            @RequestBody @Valid CreatePaymentRequest request
    ) {
        guest.require(orderId, token);
        PaymentResponse response = paymentService.createPayment(orderId, request);
        return ResponseEntity.ok(WebResponse.success(response, "Payment QRIS generated successfully"));
    }

    @PostMapping("/orders/{orderId}/payment/simulate")
    public ResponseEntity<Void> simulate(@PathVariable UUID orderId,
            @RequestHeader(value = GuestAccess.HEADER, required = false) String token,
            @RequestBody @Valid Simulation request) {
        guest.require(orderId, token);
        paymentService.simulate(orderId, request.reference());
        return ResponseEntity.noContent().build();
    }

    public record Simulation(@jakarta.validation.constraints.NotBlank
            @jakarta.validation.constraints.Pattern(regexp = "DEMO-[0-9a-f]{32}") String reference) {}

    @PostMapping("/payments/webhook")
    public ResponseEntity<WebResponse<String>> handleWebhook(
            @RequestBody @Valid PaymentWebhookRequest request
    ) {
        paymentService.processWebhook(request);
        return ResponseEntity.ok(WebResponse.success("Webhook processed successfully"));
    }

    @PostMapping("/orders/{orderId}/payment/cash")
    public ResponseEntity<WebResponse<PaymentResponse>> payWithCash(
            @PathVariable UUID orderId,
            @AuthenticationPrincipal StaffPrincipal staff,
            @RequestBody @Valid com.qrorder.payment.api.dto.PayCashRequest request
    ) {
        staff.require(orders.outletForOrder(orderId).orElseThrow(() -> new AccessDeniedException("Unknown order")),
                StaffRole.CASHIER);
        PaymentResponse response = paymentService.payWithCash(orderId,
                new com.qrorder.payment.api.dto.PayCashRequest(staff.staffId(), request.tenderedAmount()));
        return ResponseEntity.ok(WebResponse.success(response, "Cash payment completed successfully"));
    }

    @PostMapping("/orders/{orderId}/payment/edc")
    public ResponseEntity<WebResponse<PaymentResponse>> payWithEdc(
            @PathVariable UUID orderId,
            @AuthenticationPrincipal StaffPrincipal staff,
            @RequestBody @Valid com.qrorder.payment.api.dto.PayEdcRequest request
    ) {
        staff.require(orders.outletForOrder(orderId).orElseThrow(() -> new AccessDeniedException("Unknown order")),
                StaffRole.CASHIER);
        PaymentResponse response = paymentService.payWithEdc(orderId, request);
        return ResponseEntity.ok(WebResponse.success(response, "EDC payment completed successfully"));
    }
}
