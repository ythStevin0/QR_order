package com.qrorder.payment.infrastructure;

import com.fasterxml.jackson.databind.JsonNode;
import com.qrorder.payment.api.dto.PaymentWebhookRequest;
import com.qrorder.shared.error.UnauthorizedException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

import java.math.BigDecimal;
import java.net.http.HttpClient;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.util.HexFormat;
import java.util.Map;

@Component
public class QrisGateway {
    public enum Mode { DISABLED, SANDBOX, LIVE }
    public enum Result { PENDING, SETTLED, EXPIRED }

    public static class Unavailable extends RuntimeException {}

    private final RestClient client;
    private final String signatureSecret;
    private final String apiBase;
    private final Mode mode;

    @org.springframework.beans.factory.annotation.Autowired
    public QrisGateway(RestClient.Builder builder,
                       @Value("${app.qris.mode:SANDBOX}") Mode mode,
                       @Value("${app.qris.server-key:}") String serverKey,
                       @Value("${app.qris.signature-secret:}") String signatureSecret) {
        this(mode, builder.requestFactory(httpFactory()), serverKey, signatureSecret);
    }

    private static JdkClientHttpRequestFactory httpFactory() {
        var factory = new JdkClientHttpRequestFactory(HttpClient.newBuilder()
                .connectTimeout(Duration.ofSeconds(3)).followRedirects(HttpClient.Redirect.NEVER).build());
        factory.setReadTimeout(Duration.ofSeconds(5));
        return factory;
    }

    QrisGateway(Mode mode, RestClient.Builder builder, String serverKey, String signatureSecret) {
        this.mode = mode;
        this.signatureSecret = signatureSecret;
        if (mode != Mode.DISABLED && (!validCredential(serverKey) || !validCredential(signatureSecret))) {
            throw new IllegalStateException("Set both MIDTRANS_SERVER_KEY and MIDTRANS_SIGNATURE_SECRET");
        }
        this.apiBase = mode == Mode.LIVE ? "https://api.midtrans.com/v2" : "https://api.sandbox.midtrans.com/v2";
        this.client = builder.baseUrl(apiBase)
                .defaultHeaders(h -> h.setBasicAuth(serverKey, ""))
                .build();
    }

    private static boolean validCredential(String value) {
        return value.length() >= 16 && !value.contains("|") &&
                value.chars().noneMatch(Character::isWhitespace);
    }

    public boolean enabled() { return mode != Mode.DISABLED; }

    public void authenticate(PaymentWebhookRequest notification) {
        if (!enabled()) throw new UnauthorizedException("Webhook disabled");
        String signed = notification.reference() + notification.statusCode() +
                notification.grossAmount() + signatureSecret;
        try {
            byte[] digest = MessageDigest.getInstance("SHA-512").digest(signed.getBytes(StandardCharsets.UTF_8));
            if (!MessageDigest.isEqual(digest, HexFormat.of().parseHex(notification.signatureKey()))) {
                throw new UnauthorizedException("Invalid notification");
            }
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    public boolean acceptsImage(String url) {
        return enabled() && url != null && url.startsWith(apiBase + "/qris/") &&
                url.substring(apiBase.length()).matches("/qris/[A-Za-z0-9_-]+/qr-code");
    }

    public String charge(String reference, long amount) {
        if (!enabled()) throw new Unavailable();
        try {
            JsonNode body = client.post().uri("/charge").contentType(MediaType.APPLICATION_JSON)
                    .body(Map.of("payment_type", "qris",
                            "transaction_details", Map.of("order_id", reference, "gross_amount", amount),
                            "custom_expiry", Map.of("expiry_duration", 15, "unit", "minute")))
                    .retrieve().body(JsonNode.class);
            if (validate(body, reference, amount) != Result.PENDING) throw new Unavailable();
            for (JsonNode action : body.path("actions")) {
                String url = action.path("url").asText();
                if ("generate-qr-code".equals(action.path("name").asText()) &&
                        acceptsImage(url)) {
                    return url;
                }
            }
            throw new Unavailable();
        } catch (RestClientException e) {
            throw new Unavailable();
        }
    }

    public Result status(String reference, long amount) {
        if (!enabled() || !reference.matches("QR-[a-f0-9]{32}")) throw new Unavailable();
        try {
            JsonNode body = client.get().uri("/{reference}/status", reference).retrieve().body(JsonNode.class);
            return validate(body, reference, amount);
        } catch (RestClientException e) {
            throw new Unavailable();
        }
    }

    static Result validate(JsonNode body, String reference, long amount) {
        if (body == null || !reference.equals(body.path("order_id").asText()) ||
                !"qris".equals(body.path("payment_type").asText()) ||
                !"IDR".equals(body.path("currency").asText()) ||
                !body.path("gross_amount").asText().matches("[0-9]{1,16}([.][0-9]{1,2})?") ||
                new BigDecimal(body.path("gross_amount").asText()).compareTo(BigDecimal.valueOf(amount)) != 0) {
            throw new Unavailable();
        }
        return switch (body.path("transaction_status").asText()) {
            case "settlement" -> {
                if (!"200".equals(body.path("status_code").asText()) ||
                        !"accept".equals(body.path("fraud_status").asText())) throw new Unavailable();
                yield Result.SETTLED;
            }
            case "expire", "cancel", "deny" -> Result.EXPIRED;
            case "pending" -> Result.PENDING;
            default -> throw new Unavailable();
        };
    }
}
