package com.qrorder.shared.config;

import com.qrorder.identity.application.JwtService;
import com.qrorder.identity.infrastructure.StaffSessionRepository;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.UUID;

@Component
public class JwtAuthenticationFilter extends OncePerRequestFilter {
    private final JwtService jwt;
    private final StaffSessionRepository sessions;

    public JwtAuthenticationFilter(JwtService jwt, StaffSessionRepository sessions) {
        this.jwt = jwt;
        this.sessions = sessions;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader("Authorization");
        if (header != null && header.startsWith("Bearer ")) {
            var claims = jwt.parseAndValidateToken(header.substring(7));
            if (claims != null) {
                sessions.findActive(UUID.fromString(claims.getId()))
                        .filter(staff -> staff.username().equals(claims.getSubject()))
                        .ifPresent(staff -> {
                            var authorities = staff.roles().stream()
                                    .map(r -> new SimpleGrantedAuthority("ROLE_" + r.role())).distinct().toList();
                            SecurityContextHolder.getContext().setAuthentication(
                                    UsernamePasswordAuthenticationToken.authenticated(staff, null, authorities));
                        });
            }
        }
        chain.doFilter(request, response);
    }
}
