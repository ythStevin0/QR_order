# Keamanan QR Order setelah audit

## Lingkungan

| Profil Spring | Pembayaran | Pengoperasian |
|---|---|---|
| `local` saja | Simulasi dengan referensi DEMO | HTTP pada 127.0.0.1. Gunakan data uji dan database terpisah. |
| `sandbox` atau tanpa profil | Midtrans Sandbox | HTTPS dengan kunci sandbox. Akun demo dinonaktifkan. |
| `prod` | Midtrans Live | HTTPS dengan kunci produksi. Aktifkan setelah uji sandbox merchant dan persetujuan rilis. |

- Atur `SPRING_PROFILES_ACTIVE` secara eksplisit. Di luar demo, siapkan `DB_PASS` dan `REDIS_PASSWORD` berbeda, masing-masing minimal 16 karakter, serta `JWT_SECRET` acak minimal 32 karakter. Simpan rahasia di pengelola rahasia lingkungan. Jangan menaruhnya di Git.
- Pasang sertifikat dan kunci privat PKCS12 melalui `TLS_KEY_STORE` dan `TLS_KEY_STORE_PASSWORD`. Server memakai TLS 1.2 atau 1.3. Jika browser memakai origin berbeda, isi `APP_CORS_ORIGINS` dengan daftar origin HTTPS tepercaya yang dipisahkan koma. Hindari wildcard. Arahkan `/api/v1` web ke backend HTTPS dan nonaktifkan buffering SSE pada proxy.
- Tetapkan `MIDTRANS_SERVER_KEY` dan, bila merchant memiliki kunci tanda tangan terpisah, `MIDTRANS_SIGNATURE_SECRET`. Saat kosong, aplikasi memakai server key untuk verifikasi. Daftarkan URL notifikasi HTTPS berakhiran `/api/v1/payments/webhook` pada akun merchant. Gunakan kredensial yang sesuai dengan profil.
- Compose memublikasikan DB dan Redis hanya pada loopback. Periksa pemetaan port kontainer lama secara terpisah. Pastikan sandi aktual pada volume PostgreSQL lama cocok. Gunakan jaringan privat dan koneksi terenkripsi bila DB atau Redis berada di mesin lain.
- Migrasi V8–V10 tetap utuh. Di luar `local`, setelah Flyway berjalan, akun admin, dapur dan kasir dengan hash demo bawaan dinonaktifkan dan sesinya dihapus. Akun yang sandinya sudah berubah dipertahankan. Siapkan staf dengan hash BCrypt unik dan peran per outlet lewat proses administrasi tepercaya sebelum membuka layanan. Periksa juga data katalog contoh.
- Untuk demo Wi-Fi di jaringan tepercaya, gunakan build Flutter khusus `--dart-define=LOCAL_DEMO=true` dan `QR_DEMO_LAN=1` pada server demo. Skrip `start-qr-order.ps1` mengaktifkan akses LAN. Jangan gunakan skrip atau build ini di produksi. Untuk Android rilis, tentukan `--dart-define=API_BASE_URL=https://HOST/api/v1`.

## Pembayaran

Backend menghitung nominal, membuat [QRIS Midtrans](https://docs.midtrans.com/reference/qris), dan hanya menerima gambar dari alamat HTTPS Midtrans yang diizinkan. Webhook harus lolos [verifikasi tanda tangan](https://docs.midtrans.com/docs/https-notification-webhooks). Sebelum pelunasan, server mengambil [status resmi](https://docs.midtrans.com/reference/get-transaction-status) dan memeriksa referensi, rupiah, nominal, jenis QRIS, settlement, kode sukses dan hasil pemeriksaan fraud. Status yang belum terkonfirmasi tetap tertunda.

Pembuatan QRIS dan pelunasan memakai kunci baris pesanan. V13 menambahkan indeks unik untuk satu pembayaran berstatus PAID per pesanan. Periksa data ganda sebelum migrasi dan rekonsiliasikan selisih secara manual tanpa menghapus catatan transaksi. Di luar demo, selama QRIS tertunda kasir harus menunggu kepastian dari penyedia. QRIS yang sudah dikonfirmasi kedaluwarsa membatalkan pesanan yang masih menunggu pembayaran, sehingga pelanggan dapat membuat pesanan baru. Notifikasi lama tidak membatalkan pesanan lunas.

Pemeriksaan otomatis memproses sampai 50 QRIS yang melewati batas 15 menit per putaran, dengan jeda 60 detik. Jika penyedia tidak dapat menentukan status, cocokkan referensi pada dashboard merchant sebelum mengambil tindakan. Jangan meminta pembayaran ulang selama status belum jelas. Tidak ada refund otomatis. Transaksi QRIS lama sebelum V13 perlu ditinjau secara terpisah.

## Akses tamu dan kuota

- Setiap checkout membuat token acak 32 byte dalam 64 karakter heksadesimal kecil dan kunci idempotensi terpisah. Kirim `X-Order-Token` dan `Idempotency-Key` pada pembuatan pesanan. Gunakan pasangan yang sama saat mengulang permintaan yang sama. Kunci berlaku 24 jam. PostgreSQL mengunci transaksi dengan kunci yang sama dan menyimpan hash token.
- Sertakan `X-Order-Token` pada detail pesanan, aliran SSE, pembuatan QRIS, dan simulasi lokal. Jangan menaruhnya di URL, tangkapan layar, atau log. Akses tamu berlaku 24 jam. Web memakai penyimpanan sesi tab dan Flutter memakai memori. Bila sesi hilang atau pesanan dibuat sebelum V13, minta bantuan staf outlet. ID pesanan saja tidak cukup.
- Maksimum JSON 64 KiB, 50 baris pesanan, 99 unit per baris, nama 100 karakter, nomor meja 20, catatan pesanan 500 dan catatan item 250. Pelanggaran ukuran JSON menghasilkan 413, validasi kolom menghasilkan 400.
- Batas per IP per menit per rute mencakup 20 pembuatan pesanan, 30 pembuatan QRIS, 30 simulasi, 60 pembukaan SSE, 600 webhook dan 300 permintaan pada rute lain. Login dibatasi 30 per IP dan 6 per username. Kuota terlampaui menghasilkan 429 dengan `Retry-After`. Periksa IP yang benar-benar terlihat server di balik proxy atau Wi-Fi bersama sebelum pilot.
- Per proses tersedia 500 koneksi SSE pelanggan, maksimal 4 per pesanan. Dapur memiliki 100 koneksi terpisah dengan batas 20 per outlet. Pembatasan aplikasi perlu dilengkapi proteksi jaringan di hosting.

## Verifikasi

Pada 16 Desember 2026, 65 tes unit dan MVC backend, 6 tes integrasi PostgreSQL 16 dan Redis 7, 9 tes Flutter serta 4 skenario Playwright lulus. Pengujian mencakup permintaan serentak, otorisasi tamu, penolakan tanda tangan salah, penundaan konfirmasi sampai status penyedia sesuai, notifikasi terlambat setelah kasir melunasi pesanan, dan pembatasan aliran SSE. Build web dan Flutter Web berhasil. Pengujian lokal belum memastikan layanan Midtrans merchant, sertifikat produksi, konfigurasi host atau kapasitas pada jam sibuk.

Jalankan `mvn test` dari backend. Untuk tes integrasi Windows, sediakan Java 21 dalam `JAVA_HOME`, Maven, Podman yang aktif dan image lokal `docker.io/library/postgres:16-alpine` serta `docker.io/library/redis:7-alpine`. Dari akar proyek gunakan proses PowerShell terpisah.

```powershell
$env:QR_TEST_PODMAN_TUNNEL = '1'
powershell.exe -NoProfile -File .\backend\test-security.ps1
```

Opsi tunnel memakai SSH mesin Podman lokal dengan verifikasi host dan port loopback 16432 serta 16379 untuk Podman rootful di Windows. Hapus variabel tersebut pada mesin yang sudah meneruskan port loopback. Tes membuat kontainer sementara dan menghentikannya setelah selesai. Profil sandbox pada tes memakai respons HTTP tiruan dan skema terpisah. Pengujian ini tidak menghubungi akun merchant.

Untuk pengujian browser, bangun Flutter Web, pastikan dependensi npm di `customer-web` dan `e2e` terpasang, lalu ulangi perintah dengan opsi `-Browser`. Tes memakai Chrome headless, Python dengan OpenCV, API sementara pada port 18089 dan server web pada port 3001 serta 5173.

Sebelum rilis, lakukan uji sandbox merchant dengan sertifikat dan domain sebenarnya, verifikasi pembatasan jaringan, uji beban pada jam sibuk, serta pastikan pemulihan cadangan berfungsi.
