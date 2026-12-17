package com.qrorder.ordering.api.dto;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;
import jakarta.validation.constraints.NotNull;

public record OrderItemRequest(
        @NotNull(message = "menuItemId must not be null")
        @Positive Long menuItemId,

        @Min(value = 1, message = "quantity must be at least 1")
        @Max(99) int quantity,

        @Size(max = 250) String notes
) {}
