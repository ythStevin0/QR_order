-- Existing orders remain available to authorized staff only.
ALTER TABLE orders ADD COLUMN guest_token_hash varchar(64);
CREATE UNIQUE INDEX ux_payment_paid_order ON payment(order_id) WHERE status = 'PAID';
CREATE INDEX idx_pending_payment_expiry ON payment(expires_at) WHERE status = 'PENDING';
CREATE INDEX idx_idempotency_expiry ON idempotency_key(expires_at);
