package com.qrorder.promotion;

import com.qrorder.catalog.infrastructure.MenuItemRepository;
import com.qrorder.ordering.domain.Order;
import com.qrorder.shared.error.BadRequestException;
import com.qrorder.shared.error.ResourceNotFoundException;
import jakarta.validation.constraints.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Set;

@Service
public class Promotions {
    private final JdbcTemplate db;
    private final MenuItemRepository menus;

    public Promotions(JdbcTemplate db, MenuItemRepository menus) {
        this.db = db;
        this.menus = menus;
    }

    public record Draft(@NotBlank @Size(max = 80) String name,
                        @Min(1) @Max(99) int percentOff,
                        @Min(0) @Max(1_000_000_000) long minimum,
                        @Positive @Max(1_000_000_000) long discountCap,
                        @Positive @Max(1_000_000) int quota,
                        @NotNull Instant startsAt, @NotNull Instant endsAt,
                        @NotNull @Size(max = 500) Set<@NotNull @Positive Long> menuIds) {}

    public record Offer(long id, String name, int percentOff, long minimum, long discountCap,
                        int quota, int used, Instant startsAt, Instant endsAt, boolean enabled,
                        Set<Long> menuIds) {
        public long discount(Order order) {
            long eligible = order.getLines().stream()
                    .filter(line -> menuIds.isEmpty() || menuIds.contains(line.getMenuItemId()))
                    .mapToLong(line -> line.getUnitPrice() * line.getQuantity()).sum();
            if (eligible < minimum) return 0;
            return Math.min(discountCap, Math.multiplyExact(eligible, percentOff) / 100);
        }
    }

    private static final String AVAILABLE = """
            AND enabled AND used < quota AND starts_at <= statement_timestamp()
            AND ends_at > statement_timestamp()
            """;

    @Transactional(readOnly = true, timeout = 15)
    public List<Offer> available(long outlet) {
        return query(AVAILABLE + " ORDER BY p.id", outlet);
    }

    public List<Offer> history(long outlet, Long before) {
        return query(" AND p.id < ? ORDER BY p.id DESC LIMIT 50", outlet, before == null ? Long.MAX_VALUE : before);
    }

    private List<Offer> query(String filters, Object... params) {
        String sql = """
                SELECT p.*, ARRAY(SELECT m.menu_item_id FROM promotion_menu m WHERE m.promotion_id=p.id) AS menu_ids
                FROM promotion p WHERE p.outlet_id=?
                """ + filters;
        return db.query(sql, (rs, row) -> new Offer(rs.getLong("id"), rs.getString("name"),
                rs.getInt("percent_off"), rs.getLong("minimum"), rs.getLong("discount_cap"),
                rs.getInt("quota"), rs.getInt("used"), rs.getTimestamp("starts_at").toInstant(),
                rs.getTimestamp("ends_at").toInstant(), rs.getBoolean("enabled"),
                Set.of((Long[]) rs.getArray("menu_ids").getArray())), params);
    }

    @Transactional
    public long create(long outlet, long staff, Draft draft) {
        if (!draft.endsAt().isAfter(draft.startsAt()) || !draft.endsAt().isAfter(Instant.now())) {
            throw new BadRequestException("Periksa waktu mulai dan berakhir promo.");
        }
        var items = menus.findAllById(draft.menuIds());
        if (items.size() != draft.menuIds().size() ||
                items.stream().anyMatch(item -> item.getOutlet().getId() != outlet)) {
            throw new BadRequestException("Menu tidak ditemukan di outlet ini.");
        }
        long id = db.queryForObject("""
                INSERT INTO promotion (outlet_id,name,percent_off,minimum,discount_cap,quota,starts_at,ends_at,created_by)
                VALUES (?,?,?,?,?,?,?,?,?) RETURNING id
                """, Long.class, outlet, draft.name().strip(), draft.percentOff(), draft.minimum(),
                draft.discountCap(), draft.quota(), Timestamp.from(draft.startsAt()), Timestamp.from(draft.endsAt()), staff);
        if (!items.isEmpty()) {
            db.batchUpdate("INSERT INTO promotion_menu (promotion_id,menu_item_id) VALUES (?,?)",
                    items, 100, (ps, item) -> {
                        ps.setLong(1, id);
                        ps.setLong(2, item.getId());
                    });
        }
        return id;
    }

    public void setEnabled(long outlet, long id, boolean enabled) {
        if (db.update("UPDATE promotion SET enabled=? WHERE outlet_id=? AND id=?", enabled, outlet, id) != 1) {
            throw new ResourceNotFoundException("Promo tidak ditemukan.");
        }
    }

    public void applyBest(Order order) {
        long best = 0;
        for (var offer : available(order.getOutlet().getId())) {
            long amount = offer.discount(order);
            if (amount > best) {
                order.applyPromotion(offer.id(), offer.name(), amount);
                best = amount;
            }
        }
    }

    public void reserve(Order order) {
        if (order.getPromotionId() == null) return;
        int claimed = db.update("UPDATE promotion SET used=used+1 WHERE outlet_id=? AND id=? " + AVAILABLE,
                order.getOutlet().getId(), order.getPromotionId());
        if (claimed != 1) throw new PriceChanged();
    }

    public static final class PriceChanged extends RuntimeException {
        public PriceChanged() {
            super("Promo atau harga berubah. Periksa total terbaru sebelum memesan lagi.");
        }
    }
}
