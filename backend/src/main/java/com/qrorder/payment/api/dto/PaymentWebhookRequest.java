package com.qrorder.payment.api.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;

@JsonIgnoreProperties(ignoreUnknown = true)
public record PaymentWebhookRequest(
        @JsonProperty("order_id") @NotBlank @Pattern(regexp = "QR-[a-f0-9]{32}") String reference,
        @JsonProperty("status_code") @NotBlank @Pattern(regexp = "[0-9]{3}") String statusCode,
        @JsonProperty("gross_amount") @NotBlank @Pattern(regexp = "[0-9]{1,16}([.][0-9]{1,2})?") String grossAmount,
        @JsonProperty("signature_key") @NotBlank @Pattern(regexp = "[a-fA-F0-9]{128}") String signatureKey
) {}
