package com.qrorder.shared.idempotency;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface IdempotencyKeyRepository extends JpaRepository<IdempotencyKey, String> {
    // Serialize only concurrent retries of the same key until transaction end.
    @org.springframework.data.jpa.repository.Query(value =
            "SELECT 1 FROM pg_advisory_xact_lock(hashtextextended(:key, 0))", nativeQuery = true)
    int lockKey(@org.springframework.data.repository.query.Param("key") String key);
}
