package com.qrorder;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.qrorder.payment.application.PaymentExpiry;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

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
        "spring.data.redis.password=${QR_TEST_PASSWORD}", "app.qris.mode=LOCAL"
})
@ActiveProfiles("local")
@AutoConfigureMockMvc
class SecurityIntegrationIT {
    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate db;
    @Autowired ObjectMapper json;
    @Autowired PaymentExpiry expiry;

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

    private String qris(String id) throws Exception {
        String response = mvc.perform(post("/api/v1/orders/" + id + "/payment")
                .header("X-Order-Token", token).contentType("application/json")
                .content("{\"provider\":\"MIDTRANS\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.simulation").value(true))
                .andReturn().getResponse().getContentAsString();
        return json.readTree(response).at("/data/reference").asText();
    }

    @Test
    void simultaneousRetriesCreateOneOrderAndOnePaymentEvent() throws Exception {
        try (var workers = Executors.newFixedThreadPool(2)) {
            var first = workers.submit(this::order);
            var second = workers.submit(this::order);
            String id = first.get();
            assertEquals(id, second.get());
            String ref = qris(id);
            assertEquals(ref, qris(id));
            Callable<Integer> simulate = () -> mvc.perform(post("/api/v1/orders/" + id + "/payment/simulate")
                    .header("X-Order-Token", token).contentType("application/json")
                    .content(json.writeValueAsString(java.util.Map.of("reference", ref))))
                    .andReturn().getResponse().getStatus();
            var a = workers.submit(simulate);
            var b = workers.submit(simulate);
            assertEquals(204, a.get());
            assertEquals(204, b.get());
            assertEquals(1, db.queryForObject("select count(*) from outbox_event where aggregate_id = ?", Integer.class, id));
            mvc.perform(get("/api/v1/orders/" + id).header("X-Order-Token", token))
                    .andExpect(status().isOk()).andExpect(jsonPath("$.data.status").value("PAID"))
                    .andExpect(jsonPath("$.data.queueNumber").isNumber());
            mvc.perform(get("/api/v1/orders/" + id).header("X-Order-Token", "b".repeat(64)))
                    .andExpect(status().isForbidden());
        }
    }

    @Test
    void demoCashPaymentSurvivesLateQrConfirmation() throws Exception {
        String id = order();
        String reference = qris(id);
        String login = mvc.perform(post("/api/v1/auth/login").contentType("application/json")
                .content("{\"username\":\"cashier1\",\"password\":\"admin123\"}"))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String cashier = "Bearer " + json.readTree(login).path("token").asText();
        mvc.perform(post("/api/v1/orders/" + id + "/payment/cash").header("Authorization", cashier)
                .contentType("application/json").content("{\"tenderedAmount\":50000}"))
                .andExpect(status().isOk());
        mvc.perform(post("/api/v1/orders/" + id + "/payment/simulate").header("X-Order-Token", token)
                .contentType("application/json").content(json.writeValueAsString(java.util.Map.of("reference", reference))))
                .andExpect(status().isNoContent());
        assertEquals(1, db.queryForObject("select count(*) from payment where order_id = ? and status = 'PAID'",
                Integer.class, UUID.fromString(id)));
        assertEquals("EXPIRED", db.queryForObject("select status from payment where reference = ?", String.class, reference));
        assertEquals(1, db.queryForObject("select count(*) from outbox_event where aggregate_id = ?", Integer.class, id));
    }

    @Test
    void expiresOnlyUnpaidOrders() throws Exception {
        String id = order();
        String ref = qris(id);
        db.update("update payment set expires_at = now() - interval '1 minute' where reference = ?", ref);
        expiry.checkOverdue();
        mvc.perform(get("/api/v1/orders/" + id).header("X-Order-Token", token))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.status").value("CANCELLED"));
    }

    @Test
    void redisActuallyCountsRequests() throws Exception {
        mvc.perform(get("/api/v1/outlets/1")).andExpect(status().isOk());
        assertNotNull(redis.opsForValue().get("ratelimit:api:GET:/api/v1/outlets/{outletId}:127.0.0.1"));
    }

    @Autowired org.springframework.data.redis.core.StringRedisTemplate redis;
}
