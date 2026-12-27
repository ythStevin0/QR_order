package com.qrorder.payment.api.dto;

import com.qrorder.payment.domain.Payment;
import com.qrorder.payment.domain.PaymentProvider;
import com.qrorder.payment.domain.PaymentStatus;

import java.time.Instant;
import java.util.UUID;

public record PaymentResponse(
        Long id,
        UUID orderId,
        PaymentProvider provider,
        String reference,
        PaymentStatus status,
        long amount,
        Instant expiresAt,
        Instant paidAt,
        String qrImageUrl
) {
    public static PaymentResponse from(Payment payment) {
        return new PaymentResponse(
                payment.getId(),
                payment.getOrder().getId(),
                payment.getProvider(),
                payment.getReference(),
                payment.getStatus(),
                payment.getAmount(),
                payment.getExpiresAt(),
                payment.getPaidAt(),
                payment instanceof com.qrorder.payment.domain.QrisPayment qr ? qr.getInvoiceUrl() : null
        );
    }
}
