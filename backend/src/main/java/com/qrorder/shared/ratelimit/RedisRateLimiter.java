package com.qrorder.shared.ratelimit;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import org.springframework.data.redis.core.RedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

@Component
public class RedisRateLimiter {
    // One atomic operation prevents a counter from surviving without a TTL.
    private static final DefaultRedisScript<Long> INCREMENT = new DefaultRedisScript<>("""
            local count = redis.call('INCR', KEYS[1])
            if count == 1 then redis.call('EXPIRE', KEYS[1], ARGV[1]) end
            return count
            """, Long.class);

    private record Window(long until, int count) {}
    private final Map<String, Window> local = new HashMap<>();
    private final RedisTemplate<String, Object> redis;

    private final Counter fallbacks;

    public RedisRateLimiter(RedisTemplate<String, Object> redis, MeterRegistry registry) {
        this.redis = redis;
        fallbacks = registry.counter("qr.ratelimit.fallback");
    }

    public boolean isAllowed(String key, int maxRequests, int windowSeconds) {
        try {
            Long count = redis.execute(INCREMENT, List.of("ratelimit:" + key), windowSeconds);
            if (count != null) return count <= maxRequests;
        } catch (org.springframework.dao.DataAccessException unavailable) {
            // Keep enforcing a bounded local window during Redis outages.
        }
        fallbacks.increment();
        return checkLocal(key, maxRequests, windowSeconds);
    }

    private synchronized boolean checkLocal(String key, int max, int seconds) {
        long now = System.currentTimeMillis();
        Window window = local.get(key);
        if (window == null || window.until() <= now) {
            if (local.size() >= 10000) {
                local.values().removeIf(value -> value.until() <= now);
                if (local.size() >= 10000) return false;
            }
            window = new Window(now + seconds * 1000L, 0);
        }
        if (window.count() >= max) return false;
        local.put(key, new Window(window.until(), window.count() + 1));
        return true;
    }
}
