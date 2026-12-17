package com.qrorder.identity.infrastructure;

import com.qrorder.identity.api.dto.StaffRoleDto;
import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.domain.StaffRole;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public class StaffSessionRepository {
    private final JdbcTemplate jdbc;

    public StaffSessionRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public void create(UUID id, long staffId, Instant expiresAt) {
        jdbc.update("DELETE FROM staff_session WHERE expires_at <= now()");
        jdbc.update("INSERT INTO staff_session (id, staff_id, expires_at) VALUES (?, ?, ?)",
                id, staffId, Timestamp.from(expiresAt));
    }

    public void revoke(UUID id) {
        jdbc.update("DELETE FROM staff_session WHERE id = ?", id);
    }

    // Check active status and current outlet grants in one query on every authenticated request.
    public Optional<StaffPrincipal> findActive(UUID id) {
        record Grant(long staffId, String username, String displayName, Instant expiry, StaffRoleDto role) {}
        List<Grant> grants = jdbc.query("""
                SELECT u.id, u.username, u.display_name, s.expires_at, r.outlet_id, r.role
                FROM staff_session s JOIN staff_user u ON u.id = s.staff_id
                JOIN staff_outlet_role r ON r.staff_id = u.id
                WHERE s.id = ? AND s.expires_at > now() AND u.is_active
                ORDER BY r.outlet_id, r.role
                """, (rs, i) -> new Grant(rs.getLong("id"), rs.getString("username"),
                rs.getString("display_name"), rs.getTimestamp("expires_at").toInstant(),
                new StaffRoleDto(rs.getLong("outlet_id"), StaffRole.valueOf(rs.getString("role")))), id);
        if (grants.isEmpty()) return Optional.empty();
        Grant first = grants.getFirst();
        return Optional.of(new StaffPrincipal(id, first.expiry(), first.staffId(), first.username(),
                first.displayName(), grants.stream().map(Grant::role).toList()));
    }
}
