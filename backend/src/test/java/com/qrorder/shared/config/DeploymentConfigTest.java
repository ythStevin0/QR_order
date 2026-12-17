package com.qrorder.shared.config;

import com.qrorder.payment.infrastructure.QrisGateway.Mode;
import org.junit.jupiter.api.Test;
import org.springframework.mock.env.MockEnvironment;

import static org.junit.jupiter.api.Assertions.*;

class DeploymentConfigTest {
    @Test
    void localPaymentsOnlyAllowedInIsolatedLocalProfile() {
        var env = new MockEnvironment();
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LOCAL));
        env.setActiveProfiles("local", "prod");
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LOCAL));
        env.setActiveProfiles("local");
        assertDoesNotThrow(() -> new DeploymentConfig(env, Mode.LOCAL));
    }

    @Test
    void productionRequiresSecretsHttpsAndExplicitOrigins() {
        var env = new MockEnvironment();
        env.setActiveProfiles("prod");
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LIVE));
        env.withProperty("app.jwt.secret", java.util.UUID.randomUUID().toString())
                .withProperty("spring.datasource.password", "postgres-test-password")
                .withProperty("spring.data.redis.password", "redis-test-password");
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LIVE));
        env.withProperty("server.ssl.enabled", "true");
        assertDoesNotThrow(() -> new DeploymentConfig(env, Mode.LIVE));
        env.withProperty("app.cors.origins", "*");
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LIVE));
    }
}
