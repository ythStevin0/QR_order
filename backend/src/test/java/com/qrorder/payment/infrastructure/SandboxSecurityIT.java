package com.qrorder.payment.infrastructure;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.bean.override.convention.TestBean;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.client.RestClient;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {
        "spring.datasource.url=jdbc:postgresql://127.0.0.1:${QR_TEST_PG_PORT}/qr_security_test?currentSchema=sandbox_it",
        "spring.flyway.default-schema=sandbox_it", "spring.datasource.username=qr_test",
        "spring.datasource.password=${QR_TEST_PASSWORD}", "spring.data.redis.host=127.0.0.1",
        "spring.data.redis.port=${QR_TEST_REDIS_PORT}", "spring.data.redis.password=${QR_TEST_PASSWORD}",
        "app.qris.mode=SANDBOX", "app.jwt.secret=${QR_TEST_PASSWORD}"
})
@ActiveProfiles("sandbox")
@AutoConfigureMockMvc
class SandboxSecurityIT {
    private static final String SECRET = "fake-test-signature-secret";
    private static final String API = "https://api.sandbox.midtrans.com/v2/";
    private static MockRestServiceServer provider;

    @TestBean QrisGateway gateway;
    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate db;
    @Autowired ObjectMapper json;

    static QrisGateway gateway() {
        var builder = RestClient.builder();
        provider = MockRestServiceServer.bindTo(builder).build();
        return new QrisGateway(QrisGateway.Mode.SANDBOX, builder, "fake-test-server-key", SECRET);
    }

    @Test
    void demoAccountsAreDisabled() {
        assertEquals(0, db.queryForObject("select count(*) from staff_user where is_active and password_hash = ?", Integer.class, com.qrorder.shared.config.DeploymentConfig.DEFAULT_PASSWORD_HASH));
    }

    @Test
    void settlementRequiresSignedNotificationAndVerifiedStatus() throws Exception {
        mvc.perform(get("/api/v1/outlets/1")).andExpect(jsonPath("$.data.qrisEnabled").value(true));
        String token = "c".repeat(64);
        String order = mvc.perform(post("/api/v1/orders").header("X-Order-Token", token)
                .header("Idempotency-Key", UUID.randomUUID()).contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"outletId":1,"orderType":"TAKE_AWAY","customerName":"QA",
                        "items":[{"menuItemId":1,"quantity":1}]}
                        """)).andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String id = json.readTree(order).at("/data/id").asText();
        String ref = "QR-" + id.replace("-", "");
        String amount = json.readTree(order).at("/data/total").asLong() + ".00";
        String image = API + "qris/test-id/qr-code";
        var data = json.createObjectNode().put("payment_type", "qris").put("currency", "IDR")
                .put("order_id", ref).put("gross_amount", amount).put("transaction_status", "pending")
                .put("status_code", "201").put("fraud_status", "accept");
        data.putArray("actions").addObject().put("name", "generate-qr-code").put("url", image);
        provider.expect(requestTo(API + "charge")).andRespond(withSuccess(data.toString(), MediaType.APPLICATION_JSON));
        provider.expect(requestTo(API + ref + "/status")).andRespond(withSuccess(data.toString(), MediaType.APPLICATION_JSON));
        data.put("transaction_status", "settlement").put("status_code", "200");
        provider.expect(requestTo(API + ref + "/status")).andRespond(withSuccess(data.toString(), MediaType.APPLICATION_JSON));
        mvc.perform(post("/api/v1/orders/" + id + "/payment").header("X-Order-Token", token)
                .contentType(MediaType.APPLICATION_JSON).content("{\"provider\":\"MIDTRANS\"}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.simulation").doesNotExist())
                .andExpect(jsonPath("$.data.qrImageUrl").value(image));
        mvc.perform(post("/api/v1/orders/" + id + "/payment/simulate").header("X-Order-Token", token)
                .contentType(MediaType.APPLICATION_JSON).content("{}")).andExpect(status().isUnauthorized());
        String path = "/api/v1/payments/webhook";
        data.put("signature_key", "0".repeat(128));
        mvc.perform(post(path).contentType(MediaType.APPLICATION_JSON).content(data.toString()))
                .andExpect(status().isUnauthorized());
        String signed = ref + "200" + amount + SECRET;
        data.put("signature_key", HexFormat.of().formatHex(MessageDigest.getInstance("SHA-512")
                .digest(signed.getBytes(StandardCharsets.UTF_8))));
        // First status check is still pending. The provider response must prevail.
        for (String expected : new String[]{"PENDING_PAYMENT", "PAID", "PAID"}) {
            mvc.perform(post(path).contentType(MediaType.APPLICATION_JSON).content(data.toString()))
                    .andExpect(status().isOk());
            assertEquals(expected, db.queryForObject("select status from orders where id = ?", String.class,
                    UUID.fromString(id)));
        }
        provider.verify();
        assertEquals(1, db.queryForObject("select count(*) from outbox_event where aggregate_id = ?", Integer.class, id));
    }
}
