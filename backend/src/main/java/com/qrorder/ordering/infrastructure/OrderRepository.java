package com.qrorder.ordering.infrastructure;

import com.qrorder.ordering.domain.Order;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

@Repository
public interface OrderRepository extends JpaRepository<Order, UUID> {

    boolean existsByIdAndGuestTokenHashAndCreatedAtAfter(UUID id, String hash, Instant cutoff);

    @org.springframework.data.jpa.repository.Lock(jakarta.persistence.LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT o FROM Order o WHERE o.id = :id")
    java.util.Optional<Order> lockForPayment(@Param("id") UUID id);

    @Query("SELECT o.outlet.id FROM Order o WHERE o.id = :id")
    java.util.Optional<Long> outletForOrder(@Param("id") UUID id);

    // Keep the literal predicate aligned with the partial index in V15, even for generic plans.
    String ACTIVE_KITCHEN = """
        SELECT o FROM Order o
        WHERE o.outlet.id = :outletId AND o.status IN (PAID, PREPARING, READY)
        """;

    @Query(ACTIVE_KITCHEN + " ORDER BY o.createdAt, o.id")
    List<Order> findFirstKitchenPage(@Param("outletId") Long outletId, Pageable pageable);

    @Query(ACTIVE_KITCHEN + """
        AND (o.createdAt, o.id) > (:afterTime, :afterId)
        ORDER BY o.createdAt, o.id
        """)
    List<Order> findNextKitchenPage(@Param("outletId") Long outletId,
                                    @Param("afterTime") Instant afterTime,
                                    @Param("afterId") UUID afterId, Pageable pageable);

    // Page orders in SQL. Order.lines is batch-loaded to avoid in-memory collection pagination.
    @Query("""
        SELECT o FROM Order o
        WHERE o.outlet.id = :outletId
        ORDER BY o.createdAt DESC, o.id DESC
    """)
    List<Order> findFirstKeysetPage(
            @Param("outletId") Long outletId,
            Pageable pageable
    );

    @Query("""
        SELECT o FROM Order o
        WHERE o.outlet.id = :outletId
          AND (o.createdAt, o.id) < (:cursorCreatedAt, :cursorId)
        ORDER BY o.createdAt DESC, o.id DESC
    """)
    List<Order> findNextKeysetPage(
            @Param("outletId") Long outletId,
            @Param("cursorCreatedAt") Instant cursorCreatedAt,
            @Param("cursorId") UUID cursorId,
            Pageable pageable
    );
}
