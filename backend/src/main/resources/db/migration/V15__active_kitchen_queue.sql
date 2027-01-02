-- Order all active statuses together without sorting the full outlet history.
CREATE INDEX idx_orders_kitchen_active ON orders (outlet_id, created_at, id)
    WHERE status IN ('PAID', 'PREPARING', 'READY');
