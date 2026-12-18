package com.qrorder.shared.metrics;

import io.micrometer.core.instrument.MeterRegistry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.Map;

/** Emit at most one aggregate alert per category per observation window. */
@Component
public class SecurityAlerts {
    private static final Logger log = LoggerFactory.getLogger(SecurityAlerts.class);
    private final MeterRegistry registry;
    private final Map<String, Long> previous = new HashMap<>();

    public SecurityAlerts(MeterRegistry registry) {
        this.registry = registry;
    }

    @Scheduled(initialDelay = 60000, fixedDelay = 60000)
    public void evaluate() {
        long denied = 0, limited = 0, errors = 0;
        for (var timer : registry.find("http.server.requests").timers()) {
            String status = timer.getId().getTag("status");
            if ("401".equals(status) || "403".equals(status)) denied += timer.count();
            if ("429".equals(status)) limited += timer.count();
            if (status != null && status.startsWith("5")) errors += timer.count();
        }
        check("access_denied", denied, 20);
        check("rate_limited", limited, 10);
        check("server_errors", errors, 5);
        var fallback = registry.find("qr.ratelimit.fallback").counter();
        if (fallback != null) check("redis_fallback", (long) fallback.count(), 1);
    }

    private void check(String category, long total, int threshold) {
        Long last = previous.put(category, total);
        long delta = last == null || last > total ? total : total - last;
        if (delta >= threshold) {
            registry.counter("qr.security.alerts", "category", category).increment();
            log.warn("SECURITY_ALERT category={} count={} threshold={}", category, delta, threshold);
        }
    }
}
