package com.qrorder.shared.ratelimit;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.HandlerInterceptor;
import org.springframework.web.servlet.HandlerMapping;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

@Configuration
public class ApiLimits implements WebMvcConfigurer, HandlerInterceptor {
    private final RedisRateLimiter limiter;

    public ApiLimits(RedisRateLimiter limiter) {
        this.limiter = limiter;
    }

    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(this).addPathPatterns("/api/v1/**");
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        if (request.getDispatcherType() != jakarta.servlet.DispatcherType.REQUEST ||
                "OPTIONS".equals(request.getMethod())) return true;
        // Matched templates prevent different order IDs from generating separate IP budgets.
        String path = String.valueOf(request.getAttribute(HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE));
        int max = path.endsWith("/auth/login") ? 30
                : path.endsWith("/payments/webhook") ? 600
                : path.endsWith("/stream") ? 60
                : path.endsWith("/payment") || path.endsWith("/simulate") ? 30
                : "POST".equals(request.getMethod()) && path.endsWith("/orders") ? 20 : 300;
        String bucket = "api:" + request.getMethod() + ":" + path + ":" + request.getRemoteAddr();
        if (limiter.isAllowed(bucket, max, 60)) return true;
        response.setStatus(429);
        response.setHeader("Retry-After", "60");
        return false;
    }
}
