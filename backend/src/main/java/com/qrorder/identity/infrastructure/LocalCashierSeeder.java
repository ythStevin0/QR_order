package com.qrorder.identity.infrastructure;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

@Component
@Profile("(default | local) & !prod")
public class LocalCashierSeeder implements ApplicationRunner {
    private final JdbcTemplate jdbc;

    public LocalCashierSeeder(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public void run(ApplicationArguments args) {
        // Same demo BCrypt hash as V10. Never change an existing user's password or grants.
        jdbc.update("""
                WITH added AS (
                    INSERT INTO staff_user (username, password_hash, display_name)
                    SELECT 'cashier1', '$2a$10$ekUCnu/ho87YRxyHSwBEtOGga1ygtRnmiOcc.IoK3syx6RmTb1Dqa', 'Kasir 1'
                    WHERE EXISTS (SELECT 1 FROM outlet WHERE id = 1)
                    ON CONFLICT (username) DO NOTHING RETURNING id
                )
                INSERT INTO staff_outlet_role (staff_id, outlet_id, role)
                SELECT id, 1, 'CASHIER' FROM added
                """);
    }
}
