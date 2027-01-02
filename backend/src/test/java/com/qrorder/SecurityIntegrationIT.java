package com.qrorder;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.qrorder.identity.infrastructure.LocalStaffSetup;
import com.qrorder.kitchen.application.KitchenService;
import com.qrorder.ordering.api.dto.OrderResponse;
import com.qrorder.ordering.application.OrderService;
import com.qrorder.promotion.CheckoutSlots;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.DefaultApplicationArguments;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties = {
        "spring.datasource.url=jdbc:postgresql://127.0.0.1:${QR_TEST_PG_PORT}/qr_security_test",
        "spring.datasource.username=qr_test", "spring.datasource.password=${QR_TEST_PASSWORD}",
        "spring.data.redis.host=127.0.0.1", "spring.data.redis.port=${QR_TEST_REDIS_PORT}",
        "spring.data.redis.password=${QR_TEST_PASSWORD}", "app.qris.mode=DISABLED",
        "app.checkout-slots=3",
        "QR_SETUP_CASHIER1=integration-cashier-password", "QR_SETUP_ADMIN=integration-admin-password"
})
@ActiveProfiles("local")
@AutoConfigureMockMvc
class SecurityIntegrationIT {
    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate db;
    @Autowired ObjectMapper json;
    @Autowired LocalStaffSetup staffSetup;
    @Autowired KitchenService kitchen;
    @Autowired OrderService orders;
    @Autowired CheckoutSlots slots;

    private final String key = UUID.randomUUID().toString();
    private final String token = "a".repeat(64);

    @Test
    @Transactional
    void kitchenAndCashierPageThroughTiedTimestampsWithoutLosingLines() {
        Long outlet = db.queryForObject("INSERT INTO outlet(name) VALUES ('Pagination') RETURNING id", Long.class);
        db.update("""
                INSERT INTO orders(id, outlet_id, order_type, status, created_at)
                SELECT gen_random_uuid(), ?, 'TAKE_AWAY',
                    CASE WHEN i = 102 THEN 'COMPLETED' ELSE (ARRAY['PAID','PREPARING','READY'])[1+i%3] END,
                    now() FROM generate_series(1,102) i
                """, outlet);
        db.update("""
                INSERT INTO order_line(order_id, menu_item_id, item_name, unit_price)
                SELECT id, n, 'Menu', 10000 FROM orders CROSS JOIN generate_series(1,2) n WHERE outlet_id = ?
                """, outlet);
        var queue = kitchen.getActiveKitchenOrders(outlet);
        assertEquals(101, queue.size());
        assertTrue(queue.stream().allMatch(o -> o.items().size() == 2 && o.status().isActiveInKitchen()));
        assertEquals(db.queryForList("SELECT id FROM orders WHERE outlet_id=? AND status <> 'COMPLETED' ORDER BY id",
                UUID.class, outlet), queue.stream().map(OrderResponse::id).toList());

        var first = orders.getOrdersByOutletKeyset(outlet, Integer.MAX_VALUE, null);
        assertEquals(100, first.data().size());
        assertTrue(first.hasMore());
        var next = orders.getOrdersByOutletKeyset(outlet, 100, first.nextCursor());
        assertFalse(next.hasMore());
        assertNull(next.nextCursor());
        var actual = java.util.stream.Stream.concat(first.data().stream(), next.data().stream())
                .map(OrderResponse::id).toList();
        assertEquals(db.queryForList("SELECT id FROM orders WHERE outlet_id=? ORDER BY id DESC", UUID.class, outlet),
                actual);
    }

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
    void checkoutSlotsReserveSubmissionCapacityAndRejectBeforeWriting() throws Exception {
        String body = """
                {"outletId":1,"orderType":"TAKE_AWAY","customerName":"Checkout",
                 "items":[{"menuItemId":1,"quantity":1}]}
                """;
        var submit = post("/api/v1/orders").header("X-Order-Token", token).header("Idempotency-Key", key)
                .contentType("application/json").content(body);
        try (var first = slots.preview(); var second = slots.preview()) {
            mvc.perform(get("/api/v1/outlets/1/promotions")).andExpect(status().isServiceUnavailable());
            mvc.perform(post("/api/v1/orders/quote").contentType("application/json").content(body))
                    .andExpect(status().isServiceUnavailable()).andExpect(header().string("Retry-After", "2"))
                    .andExpect(jsonPath("$.type").value("https://qrorder.com/errors/checkout-busy"));
            try (var last = slots.submit()) {
                var before = db.queryForObject("SELECT count(*) FROM orders", Long.class);
                mvc.perform(submit).andExpect(status().isServiceUnavailable());
                assertEquals(before, db.queryForObject("SELECT count(*) FROM orders", Long.class));
                mvc.perform(get("/api/v1/outlets/1")).andExpect(status().isOk());
            }
            mvc.perform(submit).andExpect(status().isCreated());
            assertEquals("2", redis.opsForValue().get("qr:{checkout}:count"));
        }
        mvc.perform(post("/api/v1/orders/quote").contentType("application/json")
                        .content(body.replace("\"menuItemId\":1", "\"menuItemId\":999999")))
                .andExpect(status().isNotFound());
        assertFalse(redis.hasKey("qr:{checkout}:count"));
        assertFalse(redis.hasKey("qr:{checkout}:leases"));
    }

    @Test
    void checkoutBurstSharesThreeSlotsAcrossWorkers() throws Exception {
        var replica = new CheckoutSlots(redis, 3, new SimpleMeterRegistry());
        var start = new CountDownLatch(1);
        var held = new ConcurrentLinkedQueue<CheckoutSlots.Slot>();
        try (var workers = Executors.newVirtualThreadPerTaskExecutor()) {
            var attempts = new ArrayList<Future<Boolean>>();
            for (int i = 0; i < 32; i++) {
                var instance = i % 2 == 0 ? slots : replica;
                attempts.add(workers.submit(() -> {
                    start.await();
                    try {
                        held.add(instance.submit());
                        return true;
                    } catch (CheckoutSlots.Busy full) {
                        return false;
                    }
                }));
            }
            start.countDown();
            int accepted = 0;
            for (var attempt : attempts) if (attempt.get()) accepted++;
            assertEquals(3, accepted);
            assertEquals("3", redis.opsForValue().get("qr:{checkout}:count"));
            assertEquals(3L, redis.opsForZSet().zCard("qr:{checkout}:leases"));
        } finally {
            held.forEach(CheckoutSlots.Slot::close);
        }
        assertFalse(redis.hasKey("qr:{checkout}:count"));
    }

    @Test
    void expiredSlotCannotReleaseItsReplacement() {
        String leases = "qr:{checkout}:leases";
        try (var lost = slots.submit()) {
            assertTrue(redis.getExpire(leases) > 0);
            assertTrue(redis.getExpire("qr:{checkout}:count") > 0);
            String owner = redis.opsForZSet().range(leases, 0, 0).iterator().next();
            redis.opsForZSet().add(leases, owner, 0);
            try (var one = slots.submit(); var two = slots.submit(); var three = slots.submit()) {
                lost.close();
                assertThrows(CheckoutSlots.Busy.class, slots::submit);
                assertEquals("3", redis.opsForValue().get("qr:{checkout}:count"));
            }
        }
        assertFalse(redis.hasKey(leases));
        assertFalse(redis.hasKey("qr:{checkout}:count"));
    }

    @Test
    void promotionIsScopedQuotedAndReservedExactlyOnce() throws Exception {
        String endpoint = "/api/v1/admin/outlets/1/promotions";
        String login = mvc.perform(post("/api/v1/auth/login").contentType("application/json")
                .content("{\"username\":\"admin\",\"password\":\"integration-admin-password\"}"))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String admin = "Bearer " + json.readTree(login).path("token").asText();
        String staff = cashier();
        String draft = """
                {"name":"Hemat Mie","percentOff":20,"minimum":20000,"discountCap":5000,"quota":1,
                 "startsAt":"2025-01-01T00:00:00Z","endsAt":"2099-01-01T00:00:00Z","menuIds":[1]}
                """;
        mvc.perform(get(endpoint)).andExpect(status().isUnauthorized());
        mvc.perform(post(endpoint).header("Authorization", staff).contentType("application/json").content(draft))
                .andExpect(status().isForbidden());
        mvc.perform(get("/api/v1/admin/outlets/2/promotions").header("Authorization", admin))
                .andExpect(status().isForbidden());
        mvc.perform(post(endpoint).header("Authorization", admin).contentType("application/json")
                .content(draft.replace("[1]", "[999999]"))).andExpect(status().isBadRequest());
        String response = mvc.perform(post(endpoint).header("Authorization", admin)
                .contentType("application/json").content(draft)).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        long promo = json.readTree(response).get("data").asLong();
        String toggle = endpoint + "/" + promo + "/enabled";
        String body = """
                {"outletId":1,"orderType":"TAKE_AWAY","customerName":"Promo Test",
                 "items":[{"menuItemId":1,"quantity":2},{"menuItemId":2,"quantity":1}]}
                """.strip();
        try {
            mvc.perform(get("/api/v1/outlets/1/promotions"))
                    .andExpect(status().isOk()).andExpect(jsonPath("$.data[0].name").value("Hemat Mie"))
                    .andExpect(jsonPath("$.data[0].used").doesNotExist());
            mvc.perform(post("/api/v1/orders/quote").contentType("application/json")
                    .content(body.replace("\"quantity\":2", "\"quantity\":1")))
                    .andExpect(status().isOk()).andExpect(jsonPath("$.data.discountAmount").value(0));
            mvc.perform(post("/api/v1/orders/quote").contentType("application/json").content(body))
                    .andExpect(status().isOk()).andExpect(jsonPath("$.data.discountAmount").value(5000))
                    .andExpect(jsonPath("$.data.total").value(46000));
            mvc.perform(get(endpoint).header("Authorization", admin)).andExpect(jsonPath("$.data[0].used").value(0));
            String checkout = body.substring(0, body.length()-1) +
                    ",\"expectedPrice\":{\"promotionId\":" + promo + ",\"total\":46000}}";
            java.util.function.Function<String, org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder> send =
                    id -> post("/api/v1/orders").header("X-Order-Token", token).header("Idempotency-Key", id)
                            .contentType("application/json").content(checkout);
            String secondKey = UUID.randomUUID().toString();
            mvc.perform(send.apply(UUID.randomUUID().toString()).content(checkout.replace("46000", "1")))
                    .andExpect(status().isConflict()).andExpect(jsonPath("$.type").value("https://qrorder.com/errors/price-changed"));
            try (var pool = Executors.newFixedThreadPool(2)) {
                var a = pool.submit(() -> mvc.perform(send.apply(key)).andReturn().getResponse().getStatus());
                var b = pool.submit(() -> mvc.perform(send.apply(secondKey)).andReturn().getResponse().getStatus());
                int first = a.get();
                assertEquals(java.util.Set.of(201, 409), java.util.Set.of(first, b.get()));
                var replay = mvc.perform(send.apply(first == 201 ? key : secondKey)).andExpect(status().isCreated())
                        .andExpect(jsonPath("$.data.promotionName").value("Hemat Mie"))
                        .andExpect(jsonPath("$.data.total").value(46000)).andReturn().getResponse();
                UUID orderId = UUID.fromString(json.readTree(replay.getContentAsString()).at("/data/id").asText());
                assertEquals(1, db.queryForObject("select used from promotion where id=?", Integer.class, promo));
                String cancel = "/api/v1/outlets/1/unpaid-orders/" + orderId + "/cancel";
                mvc.perform(post(cancel).header("Authorization", staff)).andExpect(status().is2xxSuccessful());
                mvc.perform(post(cancel).header("Authorization", staff)).andExpect(status().isConflict());
                assertEquals(0, db.queryForObject("select used from promotion where id=?", Integer.class, promo));
            }
            // The returned quota must still have a single winner during a new burst.
            try (var workers = Executors.newVirtualThreadPerTaskExecutor()) {
                var start = new CountDownLatch(1);
                var attempts = new ArrayList<Future<Integer>>();
                for (int i = 0; i < 16; i++) {
                    attempts.add(workers.submit(() -> {
                        var request = send.apply(UUID.randomUUID().toString()).with(req -> {
                            req.setRemoteAddr("192.0.2.10");
                            return req;
                        });
                        start.await();
                        return mvc.perform(request).andReturn().getResponse().getStatus();
                    }));
                }
                start.countDown();
                int created = 0;
                for (var attempt : attempts) {
                    int status = attempt.get();
                    if (status == 201) created++;
                    else assertTrue(status == 409 || status == 503, "Unexpected response " + status);
                }
                assertEquals(1, created);
                assertEquals(1, db.queryForObject("select used from promotion where id=?", Integer.class, promo));
                assertEquals(1, db.queryForObject(
                        "select count(*) from orders where promotion_id=? and status <> 'CANCELLED'", Integer.class, promo));
            }
            assertFalse(redis.hasKey("qr:{checkout}:leases"));
        } finally {
            mvc.perform(put(toggle).param("enabled", "false").header("Authorization", admin)).andExpect(status().isOk());
        }
        mvc.perform(post("/api/v1/orders/quote").contentType("application/json").content(body))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.total").value(51750));
    }

    @Test
    @Transactional
    void oneBestOfferWinsAndOnlyQualifyingMenuItemsCount() throws Exception {
        Long outlet = db.queryForObject("INSERT INTO outlet(name,is_open) VALUES ('Promo',true) RETURNING id", Long.class);
        Long item = db.queryForObject("""
                INSERT INTO menu_item(outlet_id,name,category,price) VALUES (?,'Mie','Makan',20000) RETURNING id
                """, Long.class, outlet);
        Long drink = db.queryForObject("""
                INSERT INTO menu_item(outlet_id,name,category,price) VALUES (?,'Teh','Minum',5000) RETURNING id
                """, Long.class, outlet);
        db.update("""
                INSERT INTO promotion(outlet_id,name,percent_off,minimum,discount_cap,quota,starts_at,ends_at,created_by)
                VALUES (?, 'Semua', 10,0,9000,10,now()-interval '1 day',now()+interval '1 day',1),
                       (?, 'Lama', 90,0,9000,10,now()-interval '2 days',now()-interval '1 day',1),
                       (?, 'Besok', 90,0,9000,10,now()+interval '1 day',now()+interval '2 days',1)
                """, outlet, outlet, outlet);
        Long promo = db.queryForObject("""
                INSERT INTO promotion(outlet_id,name,percent_off,minimum,discount_cap,quota,starts_at,ends_at,created_by)
                VALUES (?, 'Teh', 60,5000,9000,10,now()-interval '1 day',now()+interval '1 day',1) RETURNING id
                """, Long.class, outlet);
        db.update("INSERT INTO promotion_menu VALUES (?,?)", promo, drink);
        String quote = """
                {"outletId":%d,"orderType":"DINE_IN","items":[{"menuItemId":%d,"quantity":1},{"menuItemId":%d,"quantity":1}]}
                """.formatted(outlet, item, drink);
        mvc.perform(post("/api/v1/orders/quote").contentType("application/json").content(quote))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.promotionName").value("Teh"))
                .andExpect(jsonPath("$.data.discountAmount").value(3000));
        db.update("UPDATE promotion SET enabled=false WHERE id=?", promo);
        mvc.perform(post("/api/v1/orders/quote").contentType("application/json").content(quote))
                .andExpect(status().isOk()).andExpect(jsonPath("$.data.promotionName").value("Semua"))
                .andExpect(jsonPath("$.data.discountAmount").value(2500));
    }

    @Test
    void exclusiveTableVisitAndOrder() throws Exception {
        String endpoint = "/api/v1/outlets/1/tables/04/open";
        String staff = cashier();
        String codes = "/api/v1/outlets/1/table-codes";
        mvc.perform(get(codes)).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/v1/outlets/1/tables")).andExpect(jsonPath("$.data[0].code").doesNotExist());
        String list = mvc.perform(get(codes).header("Authorization", staff))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        String qr = db.queryForObject("select qr_key::text from dining_table where outlet_id=1 and table_number='04'", String.class);
        assertTrue(list.contains(qr));
        String second = "b".repeat(64);
        mvc.perform(post(endpoint).header("X-Order-Token", token)).andExpect(status().isForbidden());
        mvc.perform(post("/api/v1/outlets/1/tables/05/open").header("X-Order-Token", token)
                .header("X-Table-Code", qr)).andExpect(status().isForbidden());
        mvc.perform(dineIn(token, key)).andExpect(status().isConflict());
        try (var pool = Executors.newFixedThreadPool(2)) {
            var a = pool.submit(() -> openTable(endpoint, qr, token));
            var b = pool.submit(() -> openTable(endpoint, qr, second));
            int first = a.get();
            assertEquals(java.util.Set.of(200, 409), java.util.Set.of(first, b.get()));
            String owner = first == 200 ? token : second;
            String other = first == 200 ? second : token;
            assertEquals(200, openTable(endpoint, qr, owner));
            mvc.perform(dineIn(other, key)).andExpect(status().isConflict());
            db.update("update dining_table set held_until = now() - interval '1 minute' where outlet_id=1 and table_number='04'");
            mvc.perform(dineIn(owner, key)).andExpect(status().isConflict());
            assertEquals(200, openTable(endpoint, qr, other));
            var x = pool.submit(() -> mvc.perform(dineIn(other, key)).andReturn().getResponse());
            String key2 = UUID.randomUUID().toString();
            var y = pool.submit(() -> mvc.perform(dineIn(other, key2)).andReturn().getResponse());
            boolean xWon = x.get().getStatus() == 201;
            assertEquals(java.util.Set.of(201, 409), java.util.Set.of(x.get().getStatus(), y.get().getStatus()));
            String orderId = json.readTree((xWon ? x.get() : y.get()).getContentAsString()).at("/data/id").asText();
            mvc.perform(dineIn(other, xWon ? key : key2)).andExpect(status().isCreated())
                    .andExpect(jsonPath("$.data.id").value(orderId));
            mvc.perform(post(endpoint).header("X-Order-Token", other).header("X-Table-Code", qr))
                    .andExpect(jsonPath("$.data.orderId").value(orderId));
            assertEquals(409, openTable(endpoint, qr, owner));
            String cancel = "/api/v1/outlets/1/unpaid-orders/" + orderId + "/cancel";
            mvc.perform(post(cancel)).andExpect(status().isUnauthorized());
            mvc.perform(post(cancel).header("Authorization", staff)).andExpect(status().isNoContent());
            assertEquals(200, openTable(endpoint, qr, owner));

            var next = mvc.perform(dineIn(owner, UUID.randomUUID().toString()))
                    .andExpect(status().isCreated()).andReturn().getResponse();
            String paid = json.readTree(next.getContentAsString()).at("/data/id").asText();
            mvc.perform(post("/api/v1/orders/" + paid + "/payment/cash")
                    .header("Authorization", staff).contentType("application/json")
                    .content("{\"tenderedAmount\":50000}")).andExpect(status().isOk());
            mvc.perform(post("/api/v1/outlets/1/unpaid-orders/" + paid + "/cancel")
                    .header("Authorization", staff)).andExpect(status().isConflict());
            assertEquals(409, openTable(endpoint, qr, other));
        }
    }

    private int openTable(String endpoint, String qr, String guest) throws Exception {
        return mvc.perform(post(endpoint).header("X-Order-Token", guest).header("X-Table-Code", qr))
                .andReturn().getResponse().getStatus();
    }

    private static org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder dineIn(String guest, String key) {
        return post("/api/v1/orders").header("X-Order-Token", guest).header("Idempotency-Key", key)
                .contentType("application/json").content("""
                        {"outletId":1,"orderType":"DINE_IN","tableNumber":"04","items":[{"menuItemId":1,"quantity":1}]}
                        """);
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
