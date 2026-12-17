package com.qrorder.payment.application;

import com.qrorder.payment.infrastructure.PaymentRepository;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@Component
public class PaymentExpiry {
    private final PaymentRepository repository;
    private final PaymentService service;

    public PaymentExpiry(PaymentRepository repository, PaymentService service) {
        this.repository = repository;
        this.service = service;
    }

    @Scheduled(fixedDelay = 60000, initialDelay = 30000)
    public void checkOverdue() {
        for (String reference : repository.overdueReferences()) {
            try {
                service.reconcile(reference);
            } catch (RuntimeException e) {
                LoggerFactory.getLogger(PaymentExpiry.class).warn("QRIS reconciliation deferred ({})",
                        e.getClass().getSimpleName());
            }
        }
    }
}
