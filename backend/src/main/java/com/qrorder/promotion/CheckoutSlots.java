package com.qrorder.promotion;

import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataAccessException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.UUID;

@Component
public class CheckoutSlots {
    // Shared by all outlets and replicas using this database. Both keys share a Redis Cluster slot.
    private static final List<String> KEYS = List.of("qr:{checkout}:count", "qr:{checkout}:leases");
    private static final DefaultRedisScript<Long> ACQUIRE = new DefaultRedisScript<>("""
            local clock = redis.call('TIME')
            local now = clock[1] * 1000 + math.floor(clock[2] / 1000)
            local ttl = 60000
            redis.call('ZREMRANGEBYSCORE', KEYS[2], '-inf', now)
            if redis.call('ZSCORE', KEYS[2], ARGV[1]) then return 1 end
            -- Reconcile after a crashed worker, expired lease or eviction of just one key.
            local count = tonumber(redis.call('GET', KEYS[1]) or '0')
            local live = redis.call('ZCARD', KEYS[2])
            if count ~= live then
                count = live
                redis.call('SET', KEYS[1], count, 'PX', ttl)
            end
            if count >= tonumber(ARGV[2]) then return 0 end
            redis.call('INCR', KEYS[1])
            redis.call('ZADD', KEYS[2], now + ttl, ARGV[1])
            redis.call('PEXPIRE', KEYS[1], ttl)
            redis.call('PEXPIRE', KEYS[2], ttl)
            return 1
            """, Long.class);

    private static final DefaultRedisScript<Long> RELEASE = new DefaultRedisScript<>("""
            if redis.call('ZREM', KEYS[2], ARGV[1]) == 0 then return 0 end
            if redis.call('EXISTS', KEYS[1]) == 1 and redis.call('DECR', KEYS[1]) <= 0 then
                redis.call('DEL', KEYS[1])
            end
            return 1
            """, Long.class);

    private final StringRedisTemplate redis;
    private final int capacity;
    private final Counter rejected;
    private final Counter unavailable;
    private final Counter releaseFailed;

    public CheckoutSlots(StringRedisTemplate redis, @Value("${app.checkout-slots}") int capacity,
                         MeterRegistry registry) {
        if (capacity < 1) throw new IllegalArgumentException("CHECKOUT_SLOTS must be positive");
        this.redis = redis;
        this.capacity = capacity;
        rejected = registry.counter("qr.checkout.slots.rejected");
        unavailable = registry.counter("qr.checkout.slots.unavailable");
        releaseFailed = registry.counter("qr.checkout.slots.release.failed");
    }

    public Slot preview() {
        // Keep the last slot available for order submission during a browsing spike.
        return acquire(Math.max(1, capacity - 1));
    }

    public Slot submit() {
        return acquire(capacity);
    }

    private Slot acquire(int limit) {
        String owner = UUID.randomUUID().toString();
        Long granted;
        try {
            granted = redis.execute(ACQUIRE, KEYS, owner, Integer.toString(limit));
        } catch (DataAccessException ex) {
            granted = null;
        }
        if (granted == null) {
            unavailable.increment();
            throw new Busy();
        }
        if (granted != 1) {
            rejected.increment();
            throw new Busy();
        }
        return () -> {
            try {
                redis.execute(RELEASE, KEYS, owner);
            } catch (DataAccessException ex) {
                // The lease expires on its own. Never replace a committed order's response.
                releaseFailed.increment();
            }
        };
    }

    public interface Slot extends AutoCloseable {
        @Override void close();
    }

    public static final class Busy extends RuntimeException {
        public Busy() {
            super("Layanan pemesanan sedang sibuk. Coba lagi dalam 2 detik.", null, false, false);
        }
    }
}
