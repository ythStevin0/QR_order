package com.qrorder.identity.application;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Date;
import java.util.List;
import java.util.UUID;

@Service
public class JwtService {

    private final SecretKey secretKey;
    private final long expirationMs;

    public JwtService(
            @Value("${app.jwt.secret:}") String secret,
            @Value("${app.jwt.expiration-ms:3600000}") long expirationMs
    ) {
        this.secretKey = secret.isBlank() ? Jwts.SIG.HS256.key().build() : Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
        this.expirationMs = expirationMs;
    }

    public record IssuedToken(UUID id, String value, Instant expiresAt) {}

    public IssuedToken issueToken(Long staffId, String username, List<String> roles) {
        UUID id = UUID.randomUUID();
        Instant now = Instant.now();
        Instant expiry = now.plusMillis(expirationMs).truncatedTo(java.time.temporal.ChronoUnit.SECONDS);

        String value = Jwts.builder()
                .id(id.toString())
                .subject(username)
                .claim("staffId", staffId)
                .claim("roles", roles)
                .issuedAt(Date.from(now))
                .expiration(Date.from(expiry))
                .signWith(secretKey)
                .compact();
        return new IssuedToken(id, value, expiry);
    }

    public Claims parseAndValidateToken(String token) {
        try {
            Claims claims = Jwts.parser()
                    .verifyWith(secretKey)
                    .build()
                    .parseSignedClaims(token)
                    .getPayload();
            if (claims.getId() == null || claims.getExpiration() == null || claims.getSubject() == null) {
                return null;
            }
            UUID.fromString(claims.getId());
            return claims;
        } catch (JwtException | IllegalArgumentException e) {
            return null;
        }
    }

    public boolean isTokenValid(String token) {
        return parseAndValidateToken(token) != null;
    }

    public String extractUsername(String token) {
        Claims claims = parseAndValidateToken(token);
        return claims != null ? claims.getSubject() : null;
    }
}
