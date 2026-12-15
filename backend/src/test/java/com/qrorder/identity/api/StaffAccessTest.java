package com.qrorder.identity.api;

import com.qrorder.identity.api.dto.StaffRoleDto;
import com.qrorder.identity.application.AuthService;
import com.qrorder.identity.application.JwtService;
import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.domain.StaffRole;
import com.qrorder.identity.infrastructure.StaffSessionRepository;
import com.qrorder.kitchen.api.KitchenController;
import com.qrorder.kitchen.application.KitchenService;
import com.qrorder.ordering.api.OrderController;
import com.qrorder.ordering.application.OrderService;
import com.qrorder.ordering.domain.OrderStatus;
import com.qrorder.ordering.infrastructure.OrderRepository;
import com.qrorder.payment.api.PaymentController;
import com.qrorder.payment.api.dto.PayCashRequest;
import com.qrorder.payment.application.PaymentService;
import com.qrorder.shared.config.SecurityConfig;
import com.qrorder.shared.ratelimit.RedisRateLimiter;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@WebMvcTest({AuthController.class, KitchenController.class, OrderController.class, PaymentController.class})
@Import({SecurityConfig.class, JwtService.class})
class StaffAccessTest {
    @Autowired MockMvc mvc;
    @Autowired JwtService jwt;
    @MockitoBean StaffSessionRepository sessions;
    @MockitoBean KitchenService kitchen;
    @MockitoBean PaymentService payment;
    @MockitoBean OrderService orders;
    @MockitoBean OrderRepository repository;
    @MockitoBean AuthService auth;
    @MockitoBean RedisRateLimiter limiter;

    private final UUID orderId = UUID.randomUUID();

    private String login(StaffRoleDto... roles) {
        String token = jwt.issueToken(17L, "operator", List.of("ADMIN")).value();
        UUID id = UUID.fromString(jwt.parseAndValidateToken(token).getId());
        when(sessions.findActive(id)).thenReturn(Optional.of(new StaffPrincipal(
                id, Instant.now().plusSeconds(60), 17L, "operator", "Staff", List.of(roles))));
        return "Bearer " + token;
    }

    @Test
    void guestCanReadOwnOrderButNotQueuesOrPayments() throws Exception {
        mvc.perform(get("/api/v1/orders/" + orderId)).andExpect(status().isOk());
        mvc.perform(get("/api/v1/orders?outletId=1")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/v1/kitchen/orders?outletId=1")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/v1/orders/" + orderId + "/payment/cash")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/v1/auth/me").header("Authorization", "Bearer invalid"))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void permissionsCannotBeCombinedAcrossOutlets() throws Exception {
        String token = login(new StaffRoleDto(1L, StaffRole.KITCHEN), new StaffRoleDto(2L, StaffRole.CASHIER));
        mvc.perform(get("/api/v1/kitchen/orders?outletId=1").header("Authorization", token)).andExpect(status().isOk());
        mvc.perform(get("/api/v1/kitchen/stream?outletId=2").header("Authorization", token)).andExpect(status().isForbidden());
        mvc.perform(get("/api/v1/orders?outletId=1").header("Authorization", token)).andExpect(status().isForbidden());
        when(repository.outletForOrder(orderId)).thenReturn(Optional.of(1L));
        mvc.perform(post("/api/v1/orders/" + orderId + "/payment/cash").header("Authorization", token)
                .contentType("application/json").content("{\"tenderedAmount\":30000}"))
                .andExpect(status().isForbidden());
        verifyNoInteractions(payment);
    }

    @Test
    void kitchenCannotMarkAnOrderPaidOrForgeTheActor() throws Exception {
        String token = login(new StaffRoleDto(1L, StaffRole.KITCHEN));
        when(repository.outletForOrder(orderId)).thenReturn(Optional.of(1L));
        String path = "/api/v1/orders/" + orderId + "/status";
        mvc.perform(patch(path).header("Authorization", token).contentType("application/json")
                .content("{\"status\":\"PAID\"}")).andExpect(status().isForbidden());
        mvc.perform(patch(path).header("Authorization", token).header("X-Staff-Username", "other")
                .contentType("application/json").content("{\"status\":\"READY\"}")).andExpect(status().isOk());
        verify(kitchen).updateOrderStatus(orderId, OrderStatus.READY, "operator");
    }

    @Test
    void cashierIdentityComesFromServerSession() throws Exception {
        String token = login(new StaffRoleDto(1L, StaffRole.CASHIER));
        when(repository.outletForOrder(orderId)).thenReturn(Optional.of(1L));
        mvc.perform(post("/api/v1/orders/" + orderId + "/payment/cash").header("Authorization", token)
                .contentType("application/json").content("{\"cashierUserId\":99,\"tenderedAmount\":30000}"))
                .andExpect(status().isOk());
        verify(payment).payWithCash(orderId, new PayCashRequest(17L, 30000L));
        mvc.perform(get("/api/v1/kitchen/orders?outletId=1").header("Authorization", token))
                .andExpect(status().isForbidden());
    }

    @Test
    void adminAccessIsScopedAndRevokedSessionFails() throws Exception {
        String token = login(new StaffRoleDto(1L, StaffRole.ADMIN));
        mvc.perform(get("/api/v1/orders?outletId=1").header("Authorization", token)).andExpect(status().isOk());
        mvc.perform(get("/api/v1/kitchen/orders?outletId=2").header("Authorization", token))
                .andExpect(status().isForbidden());
        mvc.perform(post("/api/v1/auth/logout").header("Authorization", token)).andExpect(status().isNoContent());
        UUID id = UUID.fromString(jwt.parseAndValidateToken(token.substring(7)).getId());
        verify(sessions).revoke(id);
        when(sessions.findActive(id)).thenReturn(Optional.empty());
        mvc.perform(get("/api/v1/auth/me").header("Authorization", token)).andExpect(status().isUnauthorized());
    }

    @Test
    void throttledLoginNeverReachesPasswordCheck() throws Exception {
        mvc.perform(post("/api/v1/auth/login").contentType("application/json")
                .content("{\"username\":\"staff\",\"password\":\"example\"}"))
                .andExpect(status().isTooManyRequests()).andExpect(header().string("Retry-After", "60"));
        verifyNoInteractions(auth);
    }
}
