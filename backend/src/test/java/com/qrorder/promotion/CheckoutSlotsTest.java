package com.qrorder.promotion;

import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.Test;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class CheckoutSlotsTest {
    private final StringRedisTemplate redis = mock(StringRedisTemplate.class);
    private final SimpleMeterRegistry metrics = new SimpleMeterRegistry();
    private final CheckoutSlots slots = new CheckoutSlots(redis, 3, metrics);

    @Test
    void cannotProceedWithoutConfirmedAdmission() {
        when(redis.<Long>execute(any(), anyList(), anyString(), anyString()))
                .thenThrow(new RedisConnectionFailureException("unavailable"))
                .thenReturn(null);
        assertThrows(CheckoutSlots.Busy.class, slots::preview);
        assertThrows(CheckoutSlots.Busy.class, slots::submit);
        assertEquals(2, metrics.get("qr.checkout.slots.unavailable").counter().count());
    }

    @Test
    void releaseFailureDoesNotMaskACompletedOrder() {
        when(redis.<Long>execute(any(), anyList(), anyString(), anyString())).thenReturn(1L);
        when(redis.<Long>execute(any(), anyList(), anyString()))
                .thenThrow(new RedisConnectionFailureException("unavailable"));
        var slot = slots.submit();
        assertDoesNotThrow(slot::close);
        assertEquals(1, metrics.get("qr.checkout.slots.release.failed").counter().count());
    }
}
