package com.qrorder.shared.config;

import com.qrorder.payment.infrastructure.QrisGateway.Mode;
import org.junit.jupiter.api.Test;
import org.springframework.mock.env.MockEnvironment;

import static org.junit.jupiter.api.Assertions.*;

class DeploymentConfigTest {
    @Test
    void localProfileAllowsOnlyCounterPayments() {
        var env = new MockEnvironment();
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.DISABLED));
        env.setActiveProfiles("local", "prod");
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.DISABLED));
        env.setActiveProfiles("local");
        assertDoesNotThrow(() -> new DeploymentConfig(env, Mode.DISABLED));
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LIVE));
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.SANDBOX));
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
        assertDoesNotThrow(() -> new DeploymentConfig(env, Mode.DISABLED));
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.SANDBOX));
        env.setActiveProfiles();
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.SANDBOX));
        env.setActiveProfiles("prod");
        for (String origin : new String[]{"*", "http://example.org", "https://example.org/path"}) {
            env.withProperty("app.cors.origins", origin);
            assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LIVE));
        }
        env.withProperty("app.cors.origins", "https://example.org");
        env.setActiveProfiles("prod", "tunnel");
        env.withProperty("server.address", "0.0.0.0").withProperty("server.forward-headers-strategy", "none");
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LIVE));
        env.withProperty("server.address", "127.0.0.1");
        assertDoesNotThrow(() -> new DeploymentConfig(env, Mode.LIVE));
        env.withProperty("server.forward-headers-strategy", "framework");
        assertThrows(IllegalStateException.class, () -> new DeploymentConfig(env, Mode.LIVE));
    }
}
