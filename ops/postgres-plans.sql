-- psql, PostgreSQL 16+. Use a development database with Flyway V14 or newer.
-- Only temporary rows and indexes. No customer records or application sequences.
\set ON_ERROR_STOP on
\pset format unaligned
\pset tuples_only on
BEGIN;
SET LOCAL statement_timeout = '30s';
CREATE TEMP TABLE orders (LIKE public.orders INCLUDING DEFAULTS) ON COMMIT DROP;
CREATE TEMP TABLE order_line (LIKE public.order_line) ON COMMIT DROP;
CREATE TEMP TABLE outlet AS SELECT * FROM public.outlet WITH NO DATA;
INSERT INTO pg_temp.outlet (id,name) VALUES (1,'Uji');
INSERT INTO pg_temp.orders (id,outlet_id,order_type,status,created_at,guest_token_hash)
SELECT lpad(i::text,32,'0')::uuid,1,'TAKE_AWAY',
       CASE WHEN i <= 49500 THEN 'COMPLETED'
            ELSE (ARRAY['PAID','PREPARING','READY'])[i%3+1] END,
       timestamptz '2026-01-01 00:00:00Z' + (i/5)*interval '1 minute',repeat('0',64)
FROM generate_series(1,50000) AS i;
INSERT INTO pg_temp.order_line (id,order_id,menu_item_id,item_name,unit_price,quantity,created_at)
SELECT row_number() OVER (),id,n,'Menu',10000,1,created_at FROM pg_temp.orders CROSS JOIN generate_series(1,3) AS n;
CREATE UNIQUE INDEX test_pk ON pg_temp.orders(id);
CREATE INDEX idx_orders_history ON pg_temp.orders(outlet_id,created_at DESC,id DESC);
CREATE INDEX idx_orders_kitchen_queue ON pg_temp.orders(outlet_id,status,created_at);
CREATE INDEX idx_order_line_order ON pg_temp.order_line(order_id);
ANALYZE pg_temp.orders;
ANALYZE pg_temp.order_line;
ANALYZE pg_temp.outlet;

-- OFFSET only locates a deep test cursor. Neither application query uses it.
SELECT created_at AS ts, id FROM orders WHERE outlet_id=1 ORDER BY created_at DESC, id DESC OFFSET 39999 LIMIT 1 \gset
\echo History - old predicate
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
SELECT * FROM orders WHERE outlet_id=1
AND (created_at < :'ts' OR (created_at = :'ts' AND id < :'id'))
ORDER BY created_at DESC, id DESC LIMIT 21;
\echo History - composite cursor
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
SELECT * FROM orders WHERE outlet_id=1
AND (created_at,id) < (:'ts',:'id')
ORDER BY created_at DESC, id DESC LIMIT 21;

\echo Kitchen - original full queue and line join
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
SELECT DISTINCT o.*, l.*, s.* FROM orders o
LEFT JOIN order_line l ON l.order_id = o.id
LEFT JOIN outlet s ON s.id = o.outlet_id
WHERE o.outlet_id = 1 AND o.status IN ('PAID','PREPARING','READY')
ORDER BY o.created_at ASC;
\echo Kitchen - first page without the partial index
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
SELECT o.* FROM orders o
WHERE o.outlet_id = 1 AND o.status IN ('PAID','PREPARING','READY')
ORDER BY o.created_at, o.id LIMIT 100;

CREATE INDEX idx_orders_kitchen_active ON pg_temp.orders(outlet_id, created_at, id) WHERE status IN ('PAID','PREPARING','READY');
\echo Kitchen - first page with V15
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
SELECT o.* FROM orders o
WHERE o.outlet_id = 1 AND o.status IN ('PAID','PREPARING','READY')
ORDER BY o.created_at, o.id LIMIT 100;
\echo Kitchen - one batch of order lines
SELECT array_agg(id) AS ids FROM (SELECT o.* FROM orders o
WHERE o.outlet_id = 1 AND o.status IN ('PAID','PREPARING','READY')
ORDER BY o.created_at, o.id LIMIT 100) page \gset
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
SELECT * FROM order_line WHERE order_id = ANY (:'ids'::uuid[]);
ROLLBACK;
