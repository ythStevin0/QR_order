-- QR Order, PostgreSQL. Ringkasan satu outlet tanpa identitas atau rincian kartu.
-- Sesuaikan outlet, zona waktu dan tanggal awal dengan periode uji di lapangan.
-- Gunakan database uji yang terpisah dari transaksi pelanggan.
BEGIN READ ONLY;
SET LOCAL TIME ZONE 'Asia/Jakarta';
SET LOCAL statement_timeout = '10s';

-- Pembayaran per hari penerimaan. Cocokkan dengan kas fisik dan laporan EDC.
-- Angka bruto dari catatan PAID belum mengurangi retur atau biaya penyedia.
SELECT p.paid_at::date AS hari_bayar, p.payment_type AS metode,
       count(*) AS catatan_lunas, count(DISTINCT p.order_id) AS pesanan,
       sum(p.amount) AS bruto_rp
FROM payment p
JOIN orders o ON o.id = p.order_id
WHERE o.outlet_id = 1 AND p.status = 'PAID'
  AND p.paid_at >= current_date - 6 AND p.paid_at <= now()
GROUP BY 1, 2
ORDER BY 1 DESC, 2;

-- Waktu menurut hari pesanan masuk. Durasi memakai pasangan waktu valid saja.
-- Sertakan jumlah sampel agar pesanan yang belum siap tetap terlihat.
WITH tahap AS (
    SELECT o.id, o.created_at, o.order_type,
           min(h.changed_at) FILTER (WHERE h.to_status = 'PAID') AS lunas,
           min(h.changed_at) FILTER (WHERE h.to_status = 'READY') AS siap
    FROM orders o
    LEFT JOIN order_status_history h ON h.order_id = o.id
    WHERE o.outlet_id = 1 AND o.created_at >= current_date - 6 AND o.created_at <= now()
    GROUP BY o.id
)
SELECT created_at::date AS hari_pesan, order_type AS jenis,
       count(*) AS dibuat, count(lunas) AS pernah_lunas,
       count(*) FILTER (WHERE lunas >= created_at) AS sampel_bayar,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY lunas - created_at)
           FILTER (WHERE lunas >= created_at) AS median_pesan_ke_lunas,
       count(*) FILTER (WHERE siap >= lunas) AS sampel_dapur,
       percentile_disc(0.9) WITHIN GROUP (ORDER BY siap - lunas)
           FILTER (WHERE siap >= lunas) AS p90_lunas_ke_siap
FROM tahap
GROUP BY 1, 2
ORDER BY 1 DESC, 2;

-- Semua umur pesanan. Usia 24 jam hanya untuk menandai kasus yang perlu ditinjau.
SELECT count(*) AS menunggu_pembayaran,
       count(*) FILTER (WHERE o.created_at < now() - interval '24 hours') AS lewat_24_jam,
       count(*) FILTER (
           WHERE o.created_at < now() - interval '24 hours'
             AND NOT EXISTS (SELECT 1 FROM payment p WHERE p.order_id = o.id)
       ) AS lewat_24_jam_tanpa_catatan_bayar
FROM orders o
WHERE o.outlet_id = 1 AND o.status = 'PENDING_PAYMENT';
ROLLBACK;
