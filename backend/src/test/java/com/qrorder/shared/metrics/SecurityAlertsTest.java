package com.qrorder.shared.metrics;

import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.Test;
import java.time.Duration;
import static org.junit.jupiter.api.Assertions.*;

class SecurityAlertsTest {
    @Test
    void alertsUseWindowDeltasAndBoundedCategories() {
        var meters = new SimpleMeterRegistry();
        var alerts = new SecurityAlerts(meters);
        var timer = meters.timer("http.server.requests", "status", "429");
        for (int i = 0; i < 9; i++) timer.record(Duration.ofMillis(2));
        alerts.evaluate();
        assertNull(meters.find("qr.security.alerts").counter());
        for (int i = 0; i < 10; i++) timer.record(Duration.ofMillis(2));
        meters.counter("qr.ratelimit.fallback").increment();
        alerts.evaluate();
        alerts.evaluate();
        for (String tag : new String[]{"rate_limited", "redis_fallback"}) {
            assertEquals(1, meters.get("qr.security.alerts").tag("category", tag).counter().count());
        }
    }
}
