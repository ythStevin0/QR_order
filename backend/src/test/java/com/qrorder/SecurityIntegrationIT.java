package com.qrorder;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.qrorder.identity.infrastructure.LocalStaffSetup;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.DefaultApplicationArguments;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.Executors;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {
        "spring.datasource.url=jdbc:postgresql://127.0.0.1:${QR_TEST_PG_PORT}/qr_security_test",
        "spring.datasource.username=qr_test", "spring.datasource.password=${QR_TEST_PASSWORD}",
        "spring.data.redis.host=127.0.0.1", "spring.data.redis.port=${QR_TEST_REDIS_PORT}",
        "spring.data.redis.password=${QR_TEST_PASSWORD}", "app.qris.mode=DISABLED",
        "QR_SETUP_CASHIER1=integration-cashier-password"
})
@ActiveProfiles("local")
@AutoConfigureMockMvc
class SecurityIntegrationIT {
    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate db;
    @Autowired ObjectMapper json;
    @Autowired LocalStaffSetup staffSetup;

    private final String key = UUID.randomUUID().toString();
    private final String token = "a".repeat(64);

    private String order() throws Exception {
        String body = mvc.perform(post("/api/v1/orders")
                .header("X-Order-Token", token).header("Idempotency-Key", key)
                .contentType("application/json").content("""
                        {"outletId":1,"orderType":"TAKE_AWAY","customerName":"QA",
                        "items":[{"menuItemId":1,"quantity":1}]}
                        """)).andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return json.readTree(body).at("/data/id").asText();
    }

    private String cashier() throws Exception {
        String login = mvc.perform(post("/api/v1/auth/login").contentType("application/json")
                .content("{\"username\":\"cashier1\",\"password\":\"integration-cashier-password\"}"))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return "Bearer " + json.readTree(login).path("token").asText();
    }

    @Test
    void simultaneousRetriesCreateOneOrderAndOnePaymentEvent() throws Exception {
        try (var workers = Executors.newFixedThreadPool(2)) {
            var first = workers.submit(this::order);
            var second = workers.submit(this::order);
            String id = first.get();
            assertEquals(id, second.get());
            String auth = cashier();
            Callable<Integer> pay = () -> mvc.perform(post("/api/v1/orders/" + id + "/payment/cash")
                    .header("Authorization", auth).contentType("application/json")
                    .content("{\"tenderedAmount\":50000}")).andReturn().getResponse().getStatus();
            var a = workers.submit(pay);
            var b = workers.submit(pay);
            assertEquals(java.util.Set.of(200, 400), java.util.Set.of(a.get(), b.get()));
            assertEquals(1, db.queryForObject("select count(*) from outbox_event where aggregate_id = ?", Integer.class, id));
            assertEquals(1, db.queryForObject("select count(*) from payment where order_id = ? and status = 'PAID'",
                    Integer.class, UUID.fromString(id)));
            mvc.perform(get("/api/v1/orders/" + id).header("X-Order-Token", token))
                    .andExpect(status().isOk()).andExpect(jsonPath("$.data.status").value("PAID"))
                    .andExpect(jsonPath("$.data.queueNumber").isNumber());
            mvc.perform(get("/api/v1/orders/" + id).header("X-Order-Token", "b".repeat(64)))
                    .andExpect(status().isForbidden());
        }
    }

    @Test
    void disabledQrisAndGuestRequestsCannotSettleOrders() throws Exception {
        mvc.perform(get("/api/v1/outlets/1/tables/05")).andExpect(jsonPath("$.data.qrisEnabled").value(false));
        String path = "/api/v1/orders/" + order();
        mvc.perform(post(path + "/payment").header("X-Order-Token", token).contentType("application/json")
                .content("{\"provider\":\"MIDTRANS\"}")).andExpect(status().isBadRequest());
        for (String method : java.util.List.of("simulate", "cash", "edc")) {
            mvc.perform(post(path + "/payment/" + method).header("X-Order-Token", token)
                    .contentType("application/json").content("{}")).andExpect(status().isUnauthorized());
        }
        mvc.perform(get(path).header("X-Order-Token", token))
                .andExpect(jsonPath("$.data.status").value("PENDING_PAYMENT"));
    }

    @Test
    @Transactional
    void launcherSkipsConfiguredAccountsEvenWhenAnOperatorDisabledOne() {
        db.update("""
                UPDATE staff_user SET password_hash = 'managed-test-hash', is_active = (username = 'admin')
                WHERE username IN ('admin', 'kitchen1')
                """);
        String query = "SELECT username, password_hash, is_active FROM staff_user ORDER BY username";
        var before = db.queryForList(query);
        staffSetup.run(new DefaultApplicationArguments("--setup-staff"));
        assertEquals(before, db.queryForList(query));
    }

    @Test
    void defaultPasswordsCannotSignIn() throws Exception {
        for (String username : java.util.List.of("admin", "kitchen1", "cashier1")) {
            mvc.perform(post("/api/v1/auth/login").contentType("application/json")
                    .content(json.writeValueAsString(java.util.Map.of("username", username, "password", "admin123"))))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Test
    void redisActuallyCountsRequests() throws Exception {
        mvc.perform(get("/api/v1/outlets/1")).andExpect(status().isOk());
        assertNotNull(redis.opsForValue().get("ratelimit:api:GET:/api/v1/outlets/{outletId}:127.0.0.1"));
    }

    @Autowired org.springframework.data.redis.core.StringRedisTemplate redis;
}
