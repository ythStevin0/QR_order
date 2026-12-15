package com.qrorder.identity.application;

import com.qrorder.identity.api.dto.StaffRoleDto;
import com.qrorder.identity.domain.StaffRole;
import org.springframework.security.access.AccessDeniedException;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

public record StaffPrincipal(UUID sessionId, Instant expiresAt, long staffId, String username,
                             String displayName, List<StaffRoleDto> roles) {
    public void require(long outletId, StaffRole role) {
        boolean allowed = roles.stream().anyMatch(grant -> grant.outletId() == outletId
                && (grant.role() == StaffRole.ADMIN || grant.role() == role));
        if (!allowed) {
            throw new AccessDeniedException("Access denied for this outlet");
        }
    }
}
