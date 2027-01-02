package com.qrorder.ordering.api;

import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.domain.StaffRole;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import com.qrorder.ordering.api.dto.CreateOrderRequest;
import com.qrorder.ordering.api.dto.OrderResponse;
import com.qrorder.ordering.application.OrderService;
import com.qrorder.promotion.CheckoutSlots;
import com.qrorder.shared.dto.WebResponse;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/orders")
public class OrderController {

    private final OrderService orderService;
    private final GuestAccess guest;
    private final CheckoutSlots slots;

    public OrderController(GuestAccess guest, OrderService orderService, CheckoutSlots slots) {
        this.guest = guest;
        this.orderService = orderService;
        this.slots = slots;
    }

    @PostMapping("/quote")
    public WebResponse<OrderService.Quote> quote(@RequestBody @Valid CreateOrderRequest request) {
        try (var slot = slots.preview()) {
            return WebResponse.success(orderService.quote(request));
        }
    }

    @PostMapping
    public ResponseEntity<WebResponse<OrderResponse>> createOrder(
            @RequestHeader(value = GuestAccess.HEADER, required = false) String token,
            @RequestHeader(value = "Idempotency-Key", required = false) String idempotencyKey,
            @RequestBody @Valid CreateOrderRequest request
    ) {
        GuestAccess.validateKey(idempotencyKey);
        String guestHash = GuestAccess.digest(token);
        try (var slot = slots.submit()) {
            OrderResponse response = orderService.createOrder(request, idempotencyKey, guestHash);
            return ResponseEntity.status(HttpStatus.CREATED)
                    .body(WebResponse.success(response, "Order created successfully"));
        }
    }

    @GetMapping("/{id}")
    public ResponseEntity<WebResponse<OrderResponse>> getOrderById(@PathVariable UUID id,
            @RequestHeader(value = GuestAccess.HEADER, required = false) String token) {
        guest.require(id, token);
        OrderResponse response = orderService.getOrderById(id);
        return ResponseEntity.ok(WebResponse.success(response));
    }

    @GetMapping
    public ResponseEntity<WebResponse<com.qrorder.shared.pagination.CursorPageResponse<OrderResponse>>> getOrdersKeyset(
            @AuthenticationPrincipal StaffPrincipal staff,
            @RequestParam Long outletId,
            @RequestParam(defaultValue = "20") int limit,
            @RequestParam(required = false) String cursor
    ) {
        staff.require(outletId, StaffRole.CASHIER);
        com.qrorder.shared.pagination.CursorPageResponse<OrderResponse> page = orderService.getOrdersByOutletKeyset(outletId, limit, cursor);
        return ResponseEntity.ok(WebResponse.success(page));
    }
}
