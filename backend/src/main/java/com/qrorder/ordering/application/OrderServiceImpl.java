package com.qrorder.ordering.application;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.qrorder.catalog.domain.MenuItem;
import com.qrorder.catalog.infrastructure.MenuItemRepository;
import com.qrorder.ordering.api.dto.CreateOrderRequest;
import com.qrorder.ordering.api.dto.OrderItemRequest;
import com.qrorder.ordering.api.dto.OrderResponse;
import com.qrorder.ordering.domain.*;
import com.qrorder.ordering.infrastructure.OrderRepository;
import com.qrorder.outlet.domain.Outlet;
import com.qrorder.outlet.infrastructure.OutletRepository;
import com.qrorder.promotion.Promotions;
import com.qrorder.shared.error.BadRequestException;
import com.qrorder.shared.error.IdempotencyConflictException;
import com.qrorder.shared.error.ResourceNotFoundException;
import com.qrorder.shared.idempotency.IdempotencyKey;
import com.qrorder.shared.idempotency.IdempotencyKeyRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import com.qrorder.shared.logging.CorrelationFilter;
import com.qrorder.shared.metrics.OrderMetricsService;
import com.qrorder.shared.pagination.CursorPageResponse;
import com.qrorder.shared.pagination.CursorUtils;
import org.springframework.data.domain.PageRequest;

import java.time.temporal.ChronoUnit;
import java.util.HexFormat;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Service
public class OrderServiceImpl implements OrderService {

    private static final Logger log = LoggerFactory.getLogger(OrderServiceImpl.class);

    private final OrderRepository orderRepository;
    private final MenuItemRepository menuItemRepository;
    private final TableSessions tableSessions;
    private final OutletRepository outletRepository;
    private final IdempotencyKeyRepository idempotencyKeyRepository;
    private final ObjectMapper objectMapper;
    private final OrderMetricsService orderMetricsService;
    private final Promotions promotions;

    public OrderServiceImpl(OrderRepository orderRepository,
                            MenuItemRepository menuItemRepository,
                            TableSessions tableSessions,
                            OutletRepository outletRepository,
                            IdempotencyKeyRepository idempotencyKeyRepository,
                            ObjectMapper objectMapper,
                            OrderMetricsService orderMetricsService, Promotions promotions) {
        this.orderRepository = orderRepository;
        this.menuItemRepository = menuItemRepository;
        this.tableSessions = tableSessions;
        this.outletRepository = outletRepository;
        this.idempotencyKeyRepository = idempotencyKeyRepository;
        this.objectMapper = objectMapper;
        this.orderMetricsService = orderMetricsService;
        this.promotions = promotions;
    }

    @Override
    @Transactional(readOnly = true, timeout = 15)
    public Quote quote(CreateOrderRequest request) {
        Outlet outlet = openOutlet(request.outletId());
        Order order = new Order(outlet, request.orderType(), null, null);
        price(order, request, outlet);
        return new Quote(order.getSubtotal(), order.getPromotionId(), order.getPromotionName(),
                order.getDiscountAmount(), order.getTaxAmount(), order.getServiceCharge(), order.getTotal());
    }

    @Override
    @Transactional(timeout = 15)
    public OrderResponse createOrder(CreateOrderRequest request, String idempotencyKey, String guestHash) {
        log.info("Processing order creation [outletId={}, type={}]", request.outletId(), request.orderType());

        // 1. Idempotency Check (FR-C9)
        idempotencyKeyRepository.lockKey(idempotencyKey);
        String requestHash = computeHash(request, guestHash);
        Optional<IdempotencyKey> existing = idempotencyKeyRepository.findById(idempotencyKey);
        if (existing.isPresent() && !existing.get().isExpired()) {
            IdempotencyKey key = existing.get();
            if (!key.getRequestHash().equals(requestHash)) {
                throw new IdempotencyConflictException("Request does not match this Idempotency-Key");
            }
            try {
                return objectMapper.readValue(key.getResponseBody(), OrderResponse.class);
            } catch (JsonProcessingException e) {
                throw new IllegalStateException("Stored order response unavailable", e);
            }
        }

        // 2. Validate Outlet
        Outlet outlet = openOutlet(request.outletId());

        // 3. Validate Context (DINE_IN vs TAKE_AWAY)
        String tableNumber = null;
        String customerName = null;

        if (request.orderType() == OrderType.DINE_IN) {
            if (request.tableNumber() == null || request.tableNumber().isBlank()) {
                throw new BadRequestException("tableNumber is required for DINE_IN orders");
            }
            tableNumber = request.tableNumber().trim();
            tableSessions.checkout(outlet.getId(), tableNumber, guestHash);
        } else {
            // ALUR_SISTEM.md Line 141: customerName wajib untuk take away
            if (request.customerName() == null || request.customerName().isBlank()) {
                throw new BadRequestException("customerName is required for TAKE_AWAY orders");
            }
            customerName = request.customerName().trim();
            // NOTE: queueNumber is NOT assigned here.
            // Per ALUR_SISTEM.md Line 144, queue number is only assigned
            // when status becomes PAID (via PaymentServiceImpl.processWebhook)
            // to avoid gap numbers from expired/cancelled orders.
        }

        // 4. Create Order Aggregate
        Order order = new Order(outlet, request.orderType(), tableNumber, customerName);
        order.bindGuest(guestHash);
        order.setNotes(request.notes());

        // Record initial status history
        order.getStatusHistory().add(new OrderStatusHistory(order, null, OrderStatus.PENDING_PAYMENT, "SYSTEM"));

        price(order, request, outlet);
        var expected = request.expectedPrice();
        if (expected != null && (expected.total() != order.getTotal() ||
                !java.util.Objects.equals(expected.promotionId(), order.getPromotionId()))) {
            throw new Promotions.PriceChanged();
        }
        promotions.reserve(order);

        return persist(order, idempotencyKey, requestHash);
    }

    private Outlet openOutlet(Long id) {
        Outlet outlet = outletRepository.findById(id)
                .orElseThrow(() -> new ResourceNotFoundException("Outlet not found with id: " + id));
        if (!outlet.isOpen()) {
            throw new BadRequestException("Outlet '%s' is currently closed for orders".formatted(outlet.getName()));
        }
        return outlet;
    }

    private void price(Order order, CreateOrderRequest request, Outlet outlet) {
        List<Long> ids = request.items().stream().map(OrderItemRequest::menuItemId).distinct().toList();
        var menu = menuItemRepository.findAllById(ids).stream()
                .collect(java.util.stream.Collectors.toMap(MenuItem::getId, item -> item));
        for (OrderItemRequest itemReq : request.items()) {
            MenuItem menuItem = menu.get(itemReq.menuItemId());
            if (menuItem == null) throw new ResourceNotFoundException("Menu item not found");

            if (!menuItem.getOutlet().getId().equals(outlet.getId())) {
                throw new BadRequestException("Menu item '%s' does not belong to outlet %d".formatted(menuItem.getName(), outlet.getId()));
            }
            if (!menuItem.isAvailable()) {
                throw new BadRequestException("Menu item '%s' is currently sold out".formatted(menuItem.getName()));
            }

            order.addLine(menuItem.getId(), menuItem.getName(), menuItem.getPrice(), itemReq.quantity(), itemReq.notes());
        }

        promotions.applyBest(order);
        order.calculateTotals(outlet.getTaxRate(), outlet.getServiceChargeRate());
    }

    private OrderResponse persist(Order order, String idempotencyKey, String requestHash) {
        Outlet outlet = order.getOutlet();
        Order savedOrder = orderRepository.save(order);
        CorrelationFilter.setOrderId(savedOrder.getId());
        CorrelationFilter.setOutletId(outlet.getId());
        orderMetricsService.recordOrderCreated(outlet.getId(), savedOrder.getOrderType().name());

        log.info("Order created successfully [id={}, outletId={}, type={}, total={}]",
                savedOrder.getId(), outlet.getId(), savedOrder.getOrderType(), savedOrder.getTotal());

        OrderResponse response = OrderResponse.from(savedOrder);

        try {
            String body = objectMapper.writeValueAsString(response);
            idempotencyKeyRepository.save(new IdempotencyKey(idempotencyKey, requestHash, body, 201,
                    Instant.now().plus(24, ChronoUnit.HOURS)));
        } catch (JsonProcessingException e) {
            throw new IllegalStateException("Could not store order response", e);
        }
        return response;
    }

    @Override
    @Transactional(readOnly = true)
    public OrderResponse getOrderById(UUID orderId) {
        log.info("Fetching order details [id={}]", orderId);
        Order order = orderRepository.findById(orderId)
                .orElseThrow(() -> new ResourceNotFoundException("Order not found with id: " + orderId));
        return OrderResponse.from(order);
    }

    @Override
    @Transactional(readOnly = true)
    public CursorPageResponse<OrderResponse> getOrdersByOutletKeyset(Long outletId, int limit, String cursor) {
        int effectiveLimit = Math.min(Math.max(limit, 1), 100);
        // Fetch effectiveLimit + 1 to check if another page exists without a costly COUNT(*) query
        PageRequest pageRequest = PageRequest.of(0, effectiveLimit + 1);

        if (cursor != null && cursor.length() > 128) throw new BadRequestException("Cursor terlalu panjang.");
        CursorUtils.OrderCursor decodedCursor = CursorUtils.decode(cursor);
        if (decodedCursor == null && cursor != null && !cursor.isBlank()) {
            throw new BadRequestException("Cursor tidak valid.");
        }
        List<Order> orders;
        if (decodedCursor != null) {
            orders = orderRepository.findNextKeysetPage(outletId, decodedCursor.createdAt(), decodedCursor.id(), pageRequest);
        } else {
            orders = orderRepository.findFirstKeysetPage(outletId, pageRequest);
        }

        boolean hasMore = orders.size() > effectiveLimit;
        List<Order> pagedData = hasMore ? orders.subList(0, effectiveLimit) : orders;

        String nextCursor = null;
        if (!pagedData.isEmpty() && hasMore) {
            Order last = pagedData.get(pagedData.size() - 1);
            nextCursor = CursorUtils.encode(last.getCreatedAt(), last.getId());
        }

        List<OrderResponse> responses = pagedData.stream().map(OrderResponse::from).toList();
        return CursorPageResponse.of(responses, nextCursor, hasMore, effectiveLimit);
    }

    private String computeHash(CreateOrderRequest request, String guestHash) {
        try {
            String json = guestHash + ":" + objectMapper.writeValueAsString(request);
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(json.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(hash);
        } catch (JsonProcessingException | NoSuchAlgorithmException e) {
            throw new RuntimeException("Failed to hash request for idempotency", e);
        }
    }
}
