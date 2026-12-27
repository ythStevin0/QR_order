package com.qrorder.payment.infrastructure;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.qrorder.payment.api.dto.PaymentWebhookRequest;
import com.qrorder.shared.error.UnauthorizedException;
import org.junit.jupiter.api.Test;
import org.springframework.web.client.RestClient;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;

import static org.junit.jupiter.api.Assertions.*;

class QrisGatewayTest {
    @Test
    void requiresExplicitWebhookSecretAndRejectsDashboardRows() {
        for (var mode : new QrisGateway.Mode[]{QrisGateway.Mode.SANDBOX, QrisGateway.Mode.LIVE}) {
            assertThrows(IllegalStateException.class, () ->
                    new QrisGateway(mode, RestClient.builder(), "s".repeat(32), ""));
            assertThrows(IllegalStateException.class, () ->
                    new QrisGateway(mode, RestClient.builder(), "Payment key | Active", "t".repeat(32)));
        }
    }

    @Test
    void liveAndCounterCheckoutsRejectSandboxImages() {
        var live = new QrisGateway(QrisGateway.Mode.LIVE, RestClient.builder(),
                "test-only-server-key", "test-only-signature-secret");
        var disabled = new QrisGateway(QrisGateway.Mode.DISABLED, RestClient.builder(), "", "");
        String image = "https://api.midtrans.com/v2/qris/transaction/qr-code";
        assertTrue(live.acceptsImage(image));
        assertFalse(live.acceptsImage("https://api.sandbox.midtrans.com/v2/qris/transaction/qr-code"));
        assertFalse(disabled.acceptsImage(image));
        assertThrows(QrisGateway.Unavailable.class, () -> disabled.charge("ref", 1000));
    }

    @Test
    void signatureIsBoundToOrderCodeAndExactAmount() throws Exception {
        String reference = "QR-" + "1".repeat(32);
        String secret = "test-only-signature-secret";
        var gateway = new QrisGateway(RestClient.builder(), QrisGateway.Mode.SANDBOX,
                "test-only-server-key", secret);
        String signed = reference + "200" + "1000.00" + secret;
        String signature = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-512")
                .digest(signed.getBytes(StandardCharsets.UTF_8)));
        gateway.authenticate(new PaymentWebhookRequest(reference, "200", "1000.00", signature));
        assertThrows(UnauthorizedException.class, () -> gateway.authenticate(
                new PaymentWebhookRequest(reference, "200", "1001.00", signature)));
        assertThrows(UnauthorizedException.class, () -> gateway.authenticate(
                new PaymentWebhookRequest(reference, "200", "1000.00", "0".repeat(128))));
    }

    @Test
    void acceptsOnlyMatchingProviderSettlement() throws Exception {
        var status = new ObjectMapper().createObjectNode().put("order_id", "ref").put("payment_type", "qris")
                .put("currency", "IDR").put("gross_amount", "1000.00").put("transaction_status", "settlement")
                .put("status_code", "200").put("fraud_status", "accept");
        assertEquals(QrisGateway.Result.SETTLED, QrisGateway.validate(status, "ref", 1000));
        assertThrows(QrisGateway.Unavailable.class, () -> QrisGateway.validate(status, "ref", 2000));
        assertThrows(QrisGateway.Unavailable.class, () -> QrisGateway.validate(status, "wrong", 1000));
        status.put("fraud_status", "challenge");
        assertThrows(QrisGateway.Unavailable.class, () -> QrisGateway.validate(status, "ref", 1000));
        status.put("transaction_status", "pending");
        assertEquals(QrisGateway.Result.PENDING, QrisGateway.validate(status, "ref", 1000));
    }
}
