package com.qrorder.identity.api;

import com.qrorder.identity.api.dto.LoginRequest;
import com.qrorder.identity.api.dto.LoginResponse;
import com.qrorder.identity.api.dto.StaffRoleDto;
import com.qrorder.identity.application.AuthService;
import com.qrorder.identity.application.StaffPrincipal;
import com.qrorder.identity.infrastructure.StaffSessionRepository;
import com.qrorder.shared.ratelimit.RedisRateLimiter;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;

@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {
    private final AuthService authService;
    private final StaffSessionRepository sessions;
    private final RedisRateLimiter limiter;

    public AuthController(AuthService authService, StaffSessionRepository sessions, RedisRateLimiter limiter) {
        this.authService = authService;
        this.sessions = sessions;
        this.limiter = limiter;
    }

    @PostMapping("/login")
    public ResponseEntity<?> login(@Valid @RequestBody LoginRequest request, HttpServletRequest http) {
        if (!limiter.isAllowed("login:ip:" + http.getRemoteAddr(), 30, 60)
                || !limiter.isAllowed("login:user:" + request.username().trim(), 6, 60)) {
            return ResponseEntity.status(429).header("Retry-After", "60").build();
        }
        LoginResponse response = authService.login(request);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(response);
    }

    public record Profile(String username, String displayName, List<StaffRoleDto> roles, Instant expiresAt) {}

    @GetMapping("/me")
    public Profile me(@AuthenticationPrincipal StaffPrincipal staff) {
        return new Profile(staff.username(), staff.displayName(), staff.roles(), staff.expiresAt());
    }

    @PostMapping("/logout")
    public ResponseEntity<Void> logout(@AuthenticationPrincipal StaffPrincipal staff) {
        sessions.revoke(staff.sessionId());
        return ResponseEntity.noContent().build();
    }
}
