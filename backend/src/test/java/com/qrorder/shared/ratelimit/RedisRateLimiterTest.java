package com.qrorder.shared.ratelimit;

import org.junit.jupiter.api.DisplayName;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;
import org.springframework.data.redis.core.RedisTemplate;
import org.springframework.data.redis.RedisConnectionFailureException;
import java.util.List;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.when;

class RedisRateLimiterTest {

    @Test
    @DisplayName("allows requests within threshold and blocks requests over limit")
    void testRateLimiterAllowedAndBlocked() {
        @SuppressWarnings("unchecked")
        RedisTemplate<String, Object> redisTemplate = Mockito.mock(RedisTemplate.class);
        when(redisTemplate.<Long>execute(any(), eq(List.of("ratelimit:ip_1")), eq(60)))
                .thenReturn(1L, 3L);
        RedisRateLimiter limiter = new RedisRateLimiter(redisTemplate, new SimpleMeterRegistry());

        boolean allowed1 = limiter.isAllowed("ip_1", 2, 60);
        assertThat(allowed1).isTrue();

        // 3rd request -> count = 3 (Blocked, max is 2)
        boolean allowed3 = limiter.isAllowed("ip_1", 2, 60);
        assertThat(allowed3).isFalse();
    }

    @Test
    @DisplayName("falls back gracefully when Redis throws an exception")
    void testFallbackWhenRedisFails() {
        @SuppressWarnings("unchecked")
        RedisTemplate<String, Object> redisTemplate = Mockito.mock(RedisTemplate.class);
        when(redisTemplate.<Long>execute(any(), eq(List.of("ratelimit:fallback_key")), eq(60)))
                .thenThrow(new RedisConnectionFailureException("Redis connection refused"));

        var registry = new SimpleMeterRegistry();
        RedisRateLimiter limiter = new RedisRateLimiter(redisTemplate, registry);

        // Should use in-memory fallback
        assertThat(limiter.isAllowed("fallback_key", 2, 60)).isTrue();
        assertThat(limiter.isAllowed("fallback_key", 2, 60)).isTrue();
        assertThat(limiter.isAllowed("fallback_key", 2, 60)).isFalse(); // 3rd request blocked by fallback
        assertThat(registry.get("qr.ratelimit.fallback").counter().count()).isEqualTo(3);
    }
}
