package com.qrorder.kitchen.api;

import com.qrorder.ordering.api.GuestAccess;
import com.qrorder.ordering.infrastructure.OrderRepository;
import org.springframework.security.access.AccessDeniedException;
import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.domain.StaffRole;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import com.qrorder.kitchen.api.dto.UpdateOrderStatusRequest;
import com.qrorder.kitchen.application.KitchenService;
import com.qrorder.ordering.api.dto.OrderResponse;
import com.qrorder.shared.dto.WebResponse;
import jakarta.validation.Valid;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1")
public class KitchenController {

    private final OrderRepository orders;
    private final KitchenService kitchenService;

    private final GuestAccess guest;

    public KitchenController(GuestAccess guest, KitchenService kitchenService, OrderRepository orders) {
        this.guest = guest;
        this.orders = orders;
        this.kitchenService = kitchenService;
    }

    @GetMapping("/kitchen/orders")
    public ResponseEntity<WebResponse<List<OrderResponse>>> getActiveOrders(
            @AuthenticationPrincipal StaffPrincipal staff, @RequestParam Long outletId) {
        staff.require(outletId, StaffRole.KITCHEN);
        List<OrderResponse> orders = kitchenService.getActiveKitchenOrders(outletId);
        return ResponseEntity.ok(WebResponse.success(orders));
    }

    @GetMapping(value = "/kitchen/stream", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
    public SseEmitter streamKitchenOrders(
            @AuthenticationPrincipal StaffPrincipal staff, @RequestParam Long outletId) {
        staff.require(outletId, StaffRole.KITCHEN);
        return kitchenService.registerKitchenStream(outletId);
    }

    @PatchMapping("/orders/{orderId}/status")
    public ResponseEntity<WebResponse<OrderResponse>> updateStatus(
            @PathVariable UUID orderId,
            @RequestBody @Valid UpdateOrderStatusRequest request,
            @AuthenticationPrincipal StaffPrincipal staff
    ) {
        staff.require(orders.outletForOrder(orderId).orElseThrow(() -> new AccessDeniedException("Unknown order")),
                StaffRole.KITCHEN);
        switch (request.status()) {
            case PREPARING, READY, COMPLETED -> { }
            default -> throw new AccessDeniedException("Unsupported kitchen transition");
        }
        OrderResponse response = kitchenService.updateOrderStatus(orderId, request.status(), staff.username());
        return ResponseEntity.ok(WebResponse.success(response, "Order status updated successfully"));
    }

    @GetMapping(value = "/orders/{orderId}/stream", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
    public SseEmitter streamCustomerOrderStatus(@PathVariable UUID orderId,
            @RequestHeader(value = GuestAccess.HEADER, required = false) String token) {
        guest.require(orderId, token);
        return kitchenService.registerCustomerStream(orderId);
    }
}
