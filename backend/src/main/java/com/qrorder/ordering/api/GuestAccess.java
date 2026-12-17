package com.qrorder.ordering.api;

import com.qrorder.ordering.infrastructure.OrderRepository;
import com.qrorder.shared.error.BadRequestException;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Component;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.HexFormat;
import java.util.UUID;

@Component
public class GuestAccess {
    public static final String HEADER = "X-Order-Token";
    private final OrderRepository orders;

    public GuestAccess(OrderRepository orders) {
        this.orders = orders;
    }

    public static String digest(String token) {
        if (token == null || !token.matches("[0-9a-f]{64}")) {
            throw new AccessDeniedException("Invalid order credentials");
        }
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(token.getBytes(StandardCharsets.US_ASCII)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    public static void validateKey(String key) {
        if (key == null || !key.matches("[A-Za-z0-9_-]{16,100}")) {
            throw new BadRequestException("Invalid Idempotency-Key");
        }
    }

    public void require(UUID id, String token) {
        if (!orders.existsByIdAndGuestTokenHashAndCreatedAtAfter(id, digest(token),
                Instant.now().minus(24, ChronoUnit.HOURS))) {
            throw new AccessDeniedException("Invalid order credentials");
        }
    }
}
