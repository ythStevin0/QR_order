package com.qrorder.payment.api.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/**
 * Request payload for EDC Debit/Credit Card Payment (Topik 31: Payload validation).
 */
public record PayEdcRequest(
        @NotBlank(message = "Bank name is required")
        @Size(max = 50) @Pattern(regexp = "[^\\p{Cntrl}]+") String bankName,

        @NotBlank(message = "Approval code is required")
        @Pattern(regexp = "[A-Za-z0-9_-]{1,50}") String approvalCode,

        @NotBlank(message = "Masked card number is required")
        @Pattern(regexp = "(?:[0-9]{4}|XXXX)-XXXX-XXXX-[0-9]{4}") String maskedCardNumber,

        @NotBlank(message = "Card type (DEBIT/CREDIT) is required")
        @Pattern(regexp = "DEBIT|CREDIT") String cardType
) {}
