package com.qrorder.ordering.application;

import com.qrorder.shared.error.BadRequestException;
import com.qrorder.ordering.domain.OrderStatus;
import com.qrorder.ordering.domain.OrderType;
import com.qrorder.ordering.infrastructure.OrderRepository;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.UUID;

@Service
public class TableSessions {
    private final JdbcTemplate db;
    private final OrderRepository repository;

    public TableSessions(JdbcTemplate db, OrderRepository repository) {
        this.db = db;
        this.repository = repository;
    }

    public record TableCode(String tableNumber, UUID code) {}
    public record Visit(UUID orderId) {}
    public static class Conflict extends RuntimeException {
        public Conflict(String message) { super(message); }
    }

    public List<TableCode> codes(long outlet) {
        return db.query("""
                SELECT table_number, qr_key FROM dining_table
                WHERE outlet_id = ? AND is_active ORDER BY table_number
                """, (rs, row) -> new TableCode(rs.getString(1), rs.getObject(2, UUID.class)), outlet);
    }

    private record Seat(long id, String key, String holder) {}
    private record Active(UUID id, String owner) {}

    // Both opening and checkout lock the same row before checking orders. The lock
    // is held until commit, including the insert performed by OrderServiceImpl.
    private Seat lock(long outlet, String table) {
        return db.query("""
                SELECT t.id, t.qr_key, CASE WHEN t.held_until > clock_timestamp() THEN t.held_by END
                FROM dining_table t JOIN outlet o ON t.outlet_id = o.id
                WHERE t.outlet_id = ? AND t.table_number = ? AND t.is_active AND o.is_open
                FOR UPDATE OF t
                """, (rs, row) -> new Seat(rs.getLong(1), rs.getString(2), rs.getString(3)), outlet, table)
                .stream().findFirst().orElseThrow(() -> new BadRequestException("Meja atau outlet tidak tersedia."));
    }

    private List<Active> active(long outlet, String table) {
        return db.query("""
                SELECT id, guest_token_hash FROM orders WHERE outlet_id = ? AND table_number = ?
                AND order_type = 'DINE_IN' AND status NOT IN ('COMPLETED','CANCELLED')
                LIMIT 2
                """, (rs, row) -> new Active(rs.getObject(1, UUID.class), rs.getString(2)), outlet, table);
    }

    @Transactional
    public Visit open(long outlet, String table, String code, String guestHash) {
        Seat seat = lock(outlet, table);
        if (!seat.key().equals(code)) throw new AccessDeniedException("Invalid table QR");
        var orders = active(outlet, table);
        if (orders.size() == 1 && guestHash.equals(orders.getFirst().owner())) {
            return new Visit(orders.getFirst().id());
        }
        if (!orders.isEmpty() || (seat.holder() != null && !guestHash.equals(seat.holder()))) {
            throw new Conflict("Meja sedang digunakan. Hubungi staf jika Anda sudah duduk di meja ini.");
        }
        db.update("UPDATE dining_table SET held_by = ?, held_until = clock_timestamp() + interval '15 minutes' WHERE id = ?",
                guestHash, seat.id());
        return new Visit(null);
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public void checkout(long outlet, String table, String guestHash) {
        Seat seat = lock(outlet, table);
        if (!active(outlet, table).isEmpty()) {
            throw new Conflict("Meja sudah memiliki pesanan aktif. Hubungi staf untuk bantuan.");
        }
        if (!guestHash.equals(seat.holder())) {
            throw new Conflict("Sesi meja tidak berlaku. Pindai ulang QR resmi di meja.");
        }
        db.update("UPDATE dining_table SET held_by = NULL, held_until = NULL WHERE id = ?", seat.id());
    }

    @Transactional
    public void cancelUnpaid(long outlet, UUID id, String username) {
        // Serialize with cash, EDC and QRIS. Never cancel a payment in progress.
        var order = repository.lockForPayment(id)
                .filter(o -> o.getOutlet().getId() == outlet &&
                        (o.getOrderType() == OrderType.DINE_IN || o.getPromotionId() != null))
                .orElseThrow(() -> new BadRequestException("Pesanan tidak ditemukan."));
        if (order.getStatus() != OrderStatus.PENDING_PAYMENT ||
                Boolean.TRUE.equals(db.queryForObject("SELECT EXISTS (SELECT 1 FROM payment WHERE order_id = ?)",
                        Boolean.class, id))) {
            throw new Conflict("Pesanan sudah diproses. Periksa pembayaran sebelum membatalkan pesanan.");
        }
        order.transitionTo(OrderStatus.CANCELLED, username);
    }
}
