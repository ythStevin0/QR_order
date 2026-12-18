package com.qrorder.shared.config;

import com.qrorder.payment.infrastructure.QrisGateway;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.flyway.FlywayMigrationStrategy;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Profile;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;

import java.net.URI;

@Configuration
public class DeploymentConfig {
    public DeploymentConfig(Environment env, @Value("${app.qris.mode:SANDBOX}") QrisGateway.Mode mode) {
        boolean local = env.matchesProfiles("local");
        if (local && (env.getActiveProfiles().length != 1 || mode != QrisGateway.Mode.LOCAL)) {
            throw new IllegalStateException("Use the local profile alone with demo payments");
        }
        if (local) return;
        if (env.matchesProfiles("prod") && env.matchesProfiles("sandbox")) {
            throw new IllegalStateException("Select either sandbox or prod");
        }
        if (env.matchesProfiles("tunnel") &&
                (!"127.0.0.1".equals(env.getProperty("server.address")) ||
                 !"none".equalsIgnoreCase(env.getProperty("server.forward-headers-strategy")) ||
                 !env.matchesProfiles("sandbox", "prod"))) {
            throw new IllegalStateException("Tunnel requires sandbox or prod, loopback and no forwarded header rewriting");
        }
        if (mode == QrisGateway.Mode.LOCAL || (env.matchesProfiles("prod") && mode != QrisGateway.Mode.LIVE)
                || (!env.matchesProfiles("prod") && mode == QrisGateway.Mode.LIVE)) {
            throw new IllegalStateException("Payment mode incompatible with deployment profile");
        }
        if (!env.getProperty("spring.flyway.enabled", Boolean.class, true)) {
            throw new IllegalStateException("Flyway required for demo account isolation");
        }
        String origins = env.getProperty("app.cors.origins", "");
        if (!origins.isBlank()) {
            for (String value : origins.split(",", -1)) {
                URI origin = URI.create(value.trim());
                if (!"https".equalsIgnoreCase(origin.getScheme()) || origin.getHost() == null ||
                        origin.getRawUserInfo() != null || !origin.getRawPath().isEmpty() ||
                        origin.getRawQuery() != null || origin.getRawFragment() != null ||
                        origin.getPort() == 0 || origin.getPort() > 65535 || value.endsWith(":")) {
                    throw new IllegalStateException("Configure explicit HTTPS browser origins");
                }
            }
        }
        String jwt = env.getProperty("app.jwt.secret", "");
        if (jwt.isBlank() || jwt.length() < 32 || jwt.startsWith("super-secret-key-change-")) {
            throw new IllegalStateException("Set a strong JWT_SECRET");
        }
        String db = env.getProperty("spring.datasource.password", "");
        if (db.length() < 16 || db.isBlank() || env.getProperty("spring.data.redis.password", "").trim().length() < 16) {
            throw new IllegalStateException("Require dedicated database and Redis credentials");
        }
        if (!env.getProperty("server.ssl.enabled", Boolean.class, false)) {
            throw new IllegalStateException("Configure the HTTPS keystore for non-local deployments");
        }
    }

    // Runs after both fresh and existing Flyway schemas, before the API starts.
    // Only revoke credentials distributed with this project. Preserve changed accounts.
    @Bean
    @Profile("!local")
    FlywayMigrationStrategy disableDemoLogins() {
        return flyway -> {
            flyway.migrate();
            new JdbcTemplate(flyway.getConfiguration().getDataSource()).update("""
                    WITH disabled AS (
                        UPDATE staff_user SET is_active = false
                        WHERE username IN ('admin', 'kitchen1', 'cashier1')
                        AND password_hash = '$2a$10$ekUCnu/ho87YRxyHSwBEtOGga1ygtRnmiOcc.IoK3syx6RmTb1Dqa'
                        RETURNING id
                    )
                    DELETE FROM staff_session WHERE staff_id IN (SELECT id FROM disabled)
                    """);
        };
    }
}
