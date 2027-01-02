package com.qrorder.shared.error;

import com.qrorder.shared.logging.CorrelationFilter;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.dao.OptimisticLockingFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.net.URI;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;

/**
 * Global exception handler emitting RFC 7807 Problem Details.
 * Enforces:
 * - 4xx errors logged at WARN/INFO without stack trace.
 * - 5xx errors logged at ERROR with stack trace.
 * - All responses include 'traceId' and 'timestamp' for correlation.
 */
@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    private String getTraceId() {
        String traceId = MDC.get(CorrelationFilter.TRACE_ID_MDC_KEY);
        return traceId != null ? traceId : "unknown";
    }

    private ProblemDetail buildProblem(HttpStatus status, String title, String detail, String typeSlug) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(status, detail);
        problem.setTitle(title);
        problem.setType(URI.create("https://qrorder.com/errors/" + typeSlug));
        problem.setProperty("traceId", getTraceId());
        problem.setProperty("timestamp", Instant.now());
        return problem;
    }

    @ExceptionHandler(ResourceNotFoundException.class)
    public ProblemDetail handleNotFound(ResourceNotFoundException ex) {
        log.warn("Resource not found [traceId={}]: {}", getTraceId(), ex.getMessage());
        return buildProblem(HttpStatus.NOT_FOUND, "Resource Not Found", ex.getMessage(), "not-found");
    }

    @ExceptionHandler(BadRequestException.class)
    public ProblemDetail handleBadRequest(BadRequestException ex) {
        log.warn("Bad request [traceId={}]: {}", getTraceId(), ex.getMessage());
        return buildProblem(HttpStatus.BAD_REQUEST, "Bad Request", ex.getMessage(), "bad-request");
    }

    @ExceptionHandler(org.springframework.security.access.AccessDeniedException.class)
    public ProblemDetail handleForbidden() {
        return buildProblem(HttpStatus.FORBIDDEN, "Forbidden", "Access denied", "forbidden");
    }

    @ExceptionHandler(UnauthorizedException.class)
    public ProblemDetail handleUnauthorized(UnauthorizedException ex) {
        log.warn("Unauthorized access [traceId={}]: {}", getTraceId(), ex.getMessage());
        return buildProblem(HttpStatus.UNAUTHORIZED, "Unauthorized", ex.getMessage(), "unauthorized");
    }

    @ExceptionHandler(org.springframework.http.converter.HttpMessageNotReadableException.class)
    public ProblemDetail handleMessageNotReadable(org.springframework.http.converter.HttpMessageNotReadableException ex) {
        log.warn("Malformed JSON request [traceId={}]", getTraceId());
        return buildProblem(HttpStatus.BAD_REQUEST, "Malformed JSON Request", "The request body could not be parsed or contains unrecognized fields", "malformed-json");
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ProblemDetail handleValidation(MethodArgumentNotValidException ex) {
        Map<String, String> fieldErrors = new HashMap<>();
        for (FieldError fe : ex.getBindingResult().getFieldErrors()) {
            fieldErrors.put(fe.getField(), fe.getDefaultMessage());
        }
        log.warn("Validation failure [traceId={}]: {}", getTraceId(), fieldErrors);
        ProblemDetail problem = buildProblem(HttpStatus.BAD_REQUEST, "Validation Error", "Invalid request body parameters", "validation-error");
        problem.setProperty("invalidFields", fieldErrors);
        return problem;
    }

    @ExceptionHandler(com.qrorder.ordering.application.TableSessions.Conflict.class)
    public ProblemDetail handleTableConflict(com.qrorder.ordering.application.TableSessions.Conflict ex) {
        return buildProblem(HttpStatus.CONFLICT, "Meja tidak tersedia", ex.getMessage(), "table-conflict");
    }

    @ExceptionHandler(com.qrorder.promotion.CheckoutSlots.Busy.class)
    public ProblemDetail handleCheckoutBusy(com.qrorder.promotion.CheckoutSlots.Busy ex,
                                            jakarta.servlet.http.HttpServletResponse response) {
        response.setHeader("Retry-After", "2");
        return buildProblem(HttpStatus.SERVICE_UNAVAILABLE, "Pemesanan sibuk", ex.getMessage(), "checkout-busy");
    }

    @ExceptionHandler(com.qrorder.promotion.Promotions.PriceChanged.class)
    public ProblemDetail handlePriceChange(com.qrorder.promotion.Promotions.PriceChanged ex) {
        return buildProblem(HttpStatus.CONFLICT, "Harga berubah", ex.getMessage(), "price-changed");
    }

    @ExceptionHandler(OptimisticLockingFailureException.class)
    public ProblemDetail handleOptimisticLock(OptimisticLockingFailureException ex) {
        log.warn("Concurrent update collision [traceId={}]: {}", getTraceId(), ex.getMessage());
        return buildProblem(HttpStatus.CONFLICT, "Concurrent Modification Conflict",
                "Data has been modified by another request. Please refresh and try again.", "concurrent-conflict");
    }

    @ExceptionHandler(IdempotencyConflictException.class)
    public ProblemDetail handleIdempotencyConflict(IdempotencyConflictException ex) {
        log.warn("Idempotency conflict [traceId={}]: {}", getTraceId(), ex.getMessage());
        return buildProblem(HttpStatus.UNPROCESSABLE_ENTITY, "Idempotency Conflict", ex.getMessage(), "idempotency-conflict");
    }

    @ExceptionHandler(IllegalStateException.class)
    public ProblemDetail handleIllegalState(IllegalStateException ex) {
        log.warn("Illegal state operation [traceId={}]: {}", getTraceId(), ex.getMessage());
        return buildProblem(HttpStatus.BAD_REQUEST, "Invalid Operation", ex.getMessage(), "invalid-state");
    }

    @ExceptionHandler(com.qrorder.payment.infrastructure.QrisGateway.Unavailable.class)
    public ProblemDetail gatewayUnavailable() {
        return buildProblem(HttpStatus.SERVICE_UNAVAILABLE, "Payment pending verification",
                "Status QRIS belum dapat dipastikan. Periksa pesanan ini sebelum membayar lagi.", "payment-pending");
    }

    @ExceptionHandler(com.qrorder.shared.config.JsonBodyLimit.TooLarge.class)
    public ProblemDetail tooLarge() {
        return buildProblem(HttpStatus.PAYLOAD_TOO_LARGE, "Payload too large", "Request exceeds 64 KiB", "size");
    }

    @ExceptionHandler(com.qrorder.kitchen.application.KitchenServiceImpl.StreamLimit.class)
    public org.springframework.http.ResponseEntity<Void> streamLimit() {
        return org.springframework.http.ResponseEntity.status(429).header("Retry-After", "60").build();
    }

    @ExceptionHandler(Exception.class)
    public ProblemDetail handleUnexpected(Exception ex) {
        log.error("Unhandled internal server error [traceId={}]", getTraceId(), ex);
        return buildProblem(HttpStatus.INTERNAL_SERVER_ERROR, "Internal Server Error",
                "An unexpected internal error occurred. Please contact support quoting traceId: " + getTraceId(), "internal-error");
    }
}
