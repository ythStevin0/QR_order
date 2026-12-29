-- One private QR value per physical table. Do not publish these in the public catalog.
ALTER TABLE dining_table
    ADD COLUMN qr_key uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE,
    ADD COLUMN held_by varchar(64),
    ADD COLUMN held_until timestamptz,
    ADD CONSTRAINT table_hold_pair CHECK ((held_by IS NULL) = (held_until IS NULL));

-- Preserve older orders, even if multiple orders used the same table before this migration.
CREATE INDEX idx_open_dine_in ON orders (outlet_id, table_number)
    WHERE order_type = 'DINE_IN' AND status NOT IN ('COMPLETED','CANCELLED');
