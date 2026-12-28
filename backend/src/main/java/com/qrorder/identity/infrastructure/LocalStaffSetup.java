package com.qrorder.identity.infrastructure;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.Set;

import static com.qrorder.shared.config.DeploymentConfig.DEFAULT_PASSWORD_HASH;

@Component
@Profile("local")
public class LocalStaffSetup implements ApplicationRunner {
    private final JdbcTemplate jdbc;
    private final PasswordEncoder encoder;
    private final Environment env;
    private final TransactionTemplate transaction;

    public LocalStaffSetup(JdbcTemplate jdbc, PasswordEncoder encoder, Environment env, TransactionTemplate transaction) {
        this.jdbc = jdbc;
        this.encoder = encoder;
        this.env = env;
        this.transaction = transaction;
    }

    @Override
    public void run(ApplicationArguments args) {
        var used = new HashSet<String>();
        var hashes = new LinkedHashMap<String, String>();
        boolean interactive = args.containsOption("setup-staff");
        for (String username : java.util.List.of("admin", "kitchen1", "cashier1")) {
            String key = "QR_SETUP_" + username.toUpperCase(java.util.Locale.ROOT);
            String password = interactive ? null : env.getProperty(key);
            if ((!interactive && password == null) || !needsSetup(username)) continue;
            if (interactive) password = prompt(username, used);
            if (!valid(password) || !used.add(password)) {
                throw new IllegalArgumentException("Use different staff passwords, 12 characters to 72 bytes");
            }
            hashes.put(username, encoder.encode(password));
        }
        // Avoid holding a database connection while waiting for keyboard input.
        if (!hashes.isEmpty()) transaction.executeWithoutResult(status -> hashes.forEach(this::activate));
    }

    private void activate(String username, String hash) {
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

    private boolean needsSetup(String username) {
        return Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT EXISTS (SELECT 1 FROM staff_user
                               WHERE username = ? AND NOT is_active AND password_hash = ?)
                    OR (? = 'cashier1' AND NOT EXISTS (SELECT 1 FROM staff_user WHERE username = ?)
                        AND EXISTS (SELECT 1 FROM outlet WHERE id = 1))
                """, Boolean.class, username, DEFAULT_PASSWORD_HASH, username, username));
    }

    private static boolean valid(String password) {
        return password.strip().length() >= 12 && password.getBytes(StandardCharsets.UTF_8).length <= 72;
    }

    private static String prompt(String username, Set<String> used) {
        var console = System.console();
        if (console == null) throw new IllegalStateException("Buka start-qr-order.bat di jendela interaktif untuk menyiapkan akun.");
        while (true) {
            char[] input = console.readPassword("Buat sandi %s (unik, minimal 12 karakter, maksimal 72 byte): ", username);
            if (input == null) throw new IllegalStateException("Penyiapan akun dibatalkan.");
            String password = new String(input);
            Arrays.fill(input, '\0');
            if (valid(password) && !used.contains(password)) return password;
            console.printf("Sandi terlalu pendek, terlalu panjang, atau sudah digunakan. Ulangi.%n");
        }
    }
}
