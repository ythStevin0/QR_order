CREATE TABLE promotion (
    id BIGSERIAL PRIMARY KEY,
    outlet_id BIGINT NOT NULL REFERENCES outlet(id),
    name VARCHAR(80) NOT NULL CHECK (btrim(name) <> ''),
    percent_off INTEGER NOT NULL CHECK (percent_off BETWEEN 1 AND 99),
    minimum BIGINT NOT NULL CHECK (minimum >= 0),
    discount_cap BIGINT NOT NULL CHECK (discount_cap > 0),
    quota INTEGER NOT NULL CHECK (quota > 0),
    used INTEGER NOT NULL DEFAULT 0 CHECK (used BETWEEN 0 AND quota),
    starts_at TIMESTAMPTZ NOT NULL,
    ends_at TIMESTAMPTZ NOT NULL CHECK (ends_at > starts_at),
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    created_by BIGINT NOT NULL REFERENCES staff_user(id)
);

CREATE TABLE promotion_menu (
    promotion_id BIGINT NOT NULL REFERENCES promotion(id),
    menu_item_id BIGINT NOT NULL REFERENCES menu_item(id),
    PRIMARY KEY (promotion_id, menu_item_id)
);

CREATE INDEX idx_promotion_outlet_end ON promotion(outlet_id, ends_at DESC);
CREATE INDEX idx_promotion_history ON promotion(outlet_id, id DESC);
ALTER TABLE orders
    ADD COLUMN promotion_id BIGINT REFERENCES promotion(id),
    ADD COLUMN promotion_name VARCHAR(80),
    ADD COLUMN discount_amount BIGINT NOT NULL DEFAULT 0 CHECK (discount_amount >= 0);

-- Reservation happens at checkout. Release it exactly once for any cancellation path.
CREATE FUNCTION release_promotion_quota() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    UPDATE promotion SET used = used - 1 WHERE id = OLD.promotion_id;
    RETURN NEW;
END;
$$;

CREATE TRIGGER order_promotion_cancelled AFTER UPDATE OF status ON orders
    FOR EACH ROW WHEN (OLD.promotion_id IS NOT NULL AND OLD.status <> 'CANCELLED' AND NEW.status = 'CANCELLED')
    EXECUTE FUNCTION release_promotion_quota();
