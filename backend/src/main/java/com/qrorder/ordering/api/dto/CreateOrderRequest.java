package com.qrorder.ordering.api.dto;

import com.qrorder.ordering.domain.OrderType;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.NotNull;

import java.util.List;

public record CreateOrderRequest(
        @NotNull(message = "outletId must not be null")
        @Positive Long outletId,

        @NotNull(message = "orderType must not be null")
        OrderType orderType,

        @Size(max = 20) String tableNumber,

        @Size(max = 100) String customerName,

        @Size(max = 500) String notes,

        @NotEmpty(message = "Order must contain at least one item")
        @Size(max = 50) List<@NotNull @Valid OrderItemRequest> items,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL)
        @Valid ExpectedPrice expectedPrice
) {
    public record ExpectedPrice(Long promotionId, @NotNull @Positive Long total) {}

    public CreateOrderRequest(Long outletId, OrderType orderType, String tableNumber, String customerName,
                              String notes, List<OrderItemRequest> items) {
        this(outletId, orderType, tableNumber, customerName, notes, items, null);
    }
}
