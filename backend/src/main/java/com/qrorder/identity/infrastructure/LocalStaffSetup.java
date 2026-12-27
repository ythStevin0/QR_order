package com.qrorder.identity.infrastructure;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import static com.qrorder.shared.config.DeploymentConfig.DEFAULT_PASSWORD_HASH;

@Component
@Profile("local")
public class LocalStaffSetup implements ApplicationRunner {
    private final JdbcTemplate jdbc;
    private final PasswordEncoder encoder;
    private final Environment env;

    public LocalStaffSetup(JdbcTemplate jdbc, PasswordEncoder encoder, Environment env) {
        this.jdbc = jdbc;
        this.encoder = encoder;
        this.env = env;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        var used = new java.util.HashSet<String>();
        for (String username : java.util.List.of("admin", "kitchen1", "cashier1")) {
            String key = "QR_SETUP_" + username.toUpperCase(java.util.Locale.ROOT);
            String password = env.getProperty(key);
            if (password == null) continue;
            if (password.strip().length() < 12 || password.getBytes(java.nio.charset.StandardCharsets.UTF_8).length > 72
                    || !used.add(password)) {
                throw new IllegalArgumentException("Use different staff passwords, 12 characters to 72 bytes");
            }
            String hash = encoder.encode(password);
            // Only replace a disabled, factory-provisioned credential. Never reset a managed account.
            jdbc.update("""
                    UPDATE staff_user SET password_hash = ?, is_active = true, updated_at = now()
                    WHERE username = ? AND NOT is_active AND password_hash = ?
                    """, hash, username, DEFAULT_PASSWORD_HASH);
            if ("cashier1".equals(username)) {
                jdbc.update("""
                        WITH added AS (
                            INSERT INTO staff_user (username, password_hash, display_name)
                            SELECT 'cashier1', ?, 'Kasir 1'
                            WHERE EXISTS (SELECT 1 FROM outlet WHERE id = 1)
                            ON CONFLICT (username) DO NOTHING RETURNING id
                        )
                        INSERT INTO staff_outlet_role (staff_id, outlet_id, role)
                        SELECT id, 1, 'CASHIER' FROM added
                        """, hash);
            }
        }
    }
}
