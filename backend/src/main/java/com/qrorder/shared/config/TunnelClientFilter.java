package com.qrorder.shared.config;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.context.annotation.Profile;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.net.InetAddress;
import java.net.UnknownHostException;

/** Resolve both the API and login quota address before Spring Security. */
@Component
@Profile("tunnel")
@Order(Ordered.HIGHEST_PRECEDENCE + 1)
public class TunnelClientFilter extends OncePerRequestFilter {
    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        if (!"127.0.0.1".equals(request.getRemoteAddr())) {
            response.setStatus(403);
            return;
        }
        // Local probes are excluded from the tunnel ingress rules.
        if (request.getRequestURI().startsWith("/actuator/")) {
            chain.doFilter(request, response);
            return;
        }
        var headers = request.getHeaders("CF-Connecting-IP");
        String client = headers.hasMoreElements() ? literal(headers.nextElement()) : null;
        if (client == null || headers.hasMoreElements()) {
            response.setStatus(400);
            return;
        }
        response.setHeader("Cache-Control", "private, no-store");
        chain.doFilter(new HttpServletRequestWrapper(request) {
            @Override public String getRemoteAddr() { return client; }
        }, response);
    }

    // Restrict to IP literals before parsing. Never perform a hostname lookup.
    private static String literal(String value) {
        if (value == null || value.length() > 45) return null;
        if (value.contains(":")) {
            if (!value.matches("[a-fA-F0-9:.]+")) return null;
        } else if (!value.matches("(?:0|[1-9][0-9]{0,2})(?:[.](?:0|[1-9][0-9]{0,2})){3}")) {
            return null;
        }
        try {
            return InetAddress.getByName(value).getHostAddress();
        } catch (UnknownHostException invalid) {
            return null;
        }
    }
}
