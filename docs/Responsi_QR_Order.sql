-- QR Order | Pendamping responsi | PostgreSQL 16, skema Flyway V14
-- Gunakan koneksi baru ke database latihan. Jalankan seluruh berkas.
-- Ganti dua nilai di bawah jika ingin memeriksa outlet atau meja lain.
-- Jalankan ulang setelah tahap demo berubah agar terlihat status terbaru.
-- Jika belum ada pesanan untuk meja itu, hasil 3 sampai 5 akan kosong.

BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout = '5s';
SET LOCAL responsi.outlet = '1';
SET LOCAL responsi.meja = '05';

-- 1. Periksa tiga kolom V14 tanpa menampilkan nilai kode QR atau token.
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public' AND table_name = 'dining_table'
  AND column_name IN ('qr_key', 'held_by', 'held_until')
ORDER BY ordinal_position;

-- 2. Bedakan meja aktif dalam katalog, sesi memilih menu, dan pesanan aktif.
-- Setelah checkout, held_until dikosongkan. Pesanan aktif tetap menahan meja.
SELECT t.outlet_id, t.table_number, t.is_active, t.held_until,
       COUNT(o.id) AS pesanan_aktif,
       CASE WHEN NOT t.is_active THEN 'Meja nonaktif'
            WHEN COUNT(o.id) > 0 THEN 'Ada pesanan aktif'
            WHEN t.held_until > CURRENT_TIMESTAMP THEN 'Memilih menu'
            ELSE 'Tidak ada sesi aktif' END AS kondisi_meja
FROM dining_table t
LEFT JOIN orders o ON o.outlet_id = t.outlet_id AND o.table_number = t.table_number
    AND o.order_type = 'DINE_IN' AND o.status NOT IN ('COMPLETED', 'CANCELLED')
WHERE t.outlet_id = current_setting('responsi.outlet')::bigint
  AND t.table_number = current_setting('responsi.meja')
GROUP BY t.id;

-- 3. Bandingkan jumlah harga baris pesanan dengan subtotal yang tersimpan.
-- Gunakan nama dan harga saat membeli, meskipun katalog sudah berubah.
WITH terakhir AS (
    SELECT id, status, subtotal, tax_amount, service_charge, total
    FROM orders
    WHERE outlet_id = current_setting('responsi.outlet')::bigint
      AND table_number = current_setting('responsi.meja') AND order_type = 'DINE_IN'
    ORDER BY created_at DESC, id DESC LIMIT 1
)
SELECT upper(left(o.id::text, 8)) AS kode, o.status, l.item_name, l.quantity,
       l.unit_price, l.quantity * l.unit_price AS nilai_baris,
       SUM(l.quantity * l.unit_price) OVER () AS subtotal_hitung,
       o.subtotal, o.tax_amount, o.service_charge, o.total
FROM terakhir o JOIN order_line l ON l.order_id = o.id
ORDER BY l.id;

-- 4. Ikuti perubahan status untuk pesanan yang sama.
SELECT upper(left(h.order_id::text, 8)) AS kode, h.from_status, h.to_status, h.changed_at
FROM order_status_history h
WHERE h.order_id = (
    SELECT id FROM orders
    WHERE outlet_id = current_setting('responsi.outlet')::bigint
      AND table_number = current_setting('responsi.meja') AND order_type = 'DINE_IN'
    ORDER BY created_at DESC, id DESC LIMIT 1
)
ORDER BY h.changed_at, h.id;

-- 5. LEFT JOIN mempertahankan pesanan yang belum memiliki catatan pembayaran.
-- Satu pesanan bisa memiliki beberapa percobaan, maksimal satu berstatus PAID.
WITH terakhir AS (
    SELECT id, status, total FROM orders
    WHERE outlet_id = current_setting('responsi.outlet')::bigint
      AND table_number = current_setting('responsi.meja') AND order_type = 'DINE_IN'
    ORDER BY created_at DESC, id DESC LIMIT 1
)
SELECT upper(left(o.id::text, 8)) AS kode, o.status AS status_pesanan, o.total,
       p.payment_type, p.status AS status_pembayaran, p.amount, p.paid_at,
       c.tendered_amount, c.change_amount
FROM terakhir o
LEFT JOIN payment p ON p.order_id = o.id
LEFT JOIN payment_cash c ON c.id = p.id
ORDER BY p.id;

-- 6. Hasil kosong berarti tidak ditemukan meja dengan pesanan aktif ganda
-- pada saat pemeriksaan. Data lama sebelum V14 bisa masih memiliki duplikasi.
SELECT outlet_id, table_number, COUNT(*) AS jumlah_aktif
FROM orders
WHERE outlet_id = current_setting('responsi.outlet')::bigint
  AND order_type = 'DINE_IN' AND status NOT IN ('COMPLETED', 'CANCELLED')
GROUP BY outlet_id, table_number
HAVING COUNT(*) > 1;

ROLLBACK;
