package com.qrorder.payment.infrastructure;

import com.qrorder.payment.domain.Payment;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import com.qrorder.payment.domain.PaymentStatus;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import java.util.Optional;
import java.util.UUID;

@Repository
public interface PaymentRepository extends JpaRepository<Payment, Long> {
    Optional<Payment> findByReference(String reference);
    Optional<Payment> findFirstByOrderIdAndStatusOrderByIdAsc(UUID orderId, PaymentStatus status);
    boolean existsByOrderIdAndStatus(UUID orderId, PaymentStatus status);

    @Query("select p.order.id from Payment p where p.reference = :reference")
    Optional<UUID> orderForReference(@Param("reference") String reference);

    @Query(value = """
            select reference from payment where status = 'PENDING' and expires_at <= now()
            and reference like 'QR-%'
            order by expires_at limit 50
            """, nativeQuery = true)
    java.util.List<String> overdueReferences();
}
