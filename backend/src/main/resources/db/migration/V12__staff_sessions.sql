CREATE TABLE staff_session (
    id UUID PRIMARY KEY,
    staff_id BIGINT NOT NULL REFERENCES staff_user(id) ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX idx_staff_session_expiry ON staff_session (expires_at);
CREATE INDEX idx_staff_session_staff ON staff_session (staff_id);
