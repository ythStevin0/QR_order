# QR Order

## Pesanan dari HP dan pembayaran di kasir

Jalankan dari `D:\qr_order` dengan Podman, Java 21, Maven, Flutter dan Node.js. Gunakan dua terminal PowerShell. Tutup proses lama dengan Ctrl+C sebelum mengganti versi.

**Terminal pertama** menyalakan PostgreSQL, Redis dan backend pada port 8080. Pada pemakaian pertama setelah pembaruan, atur tiga sandi berbeda untuk `admin`, `kitchen1` dan `cashier1`. Gunakan minimal 12 karakter dan maksimal 72 byte per sandi.

```powershell
powershell.exe -NoProfile -File .\backend\start-local.ps1 -SetupStaff
```

Untuk penggunaan berikutnya hilangkan `-SetupStaff`. Setelah migrasi, backend menonaktifkan akun bawaan dengan sandi lama dan mencabut sesinya. Opsi penyiapan hanya mengganti sandi bawaan yang dinonaktifkan dan membuat kasir awal jika belum ada. Sandi yang sudah diganti tetap berlaku. Periksa [status backend](http://127.0.0.1:8080/actuator/health) sampai `UP`.

**Terminal kedua** menjalankan aplikasi di port 3001. Tambahkan `-Phone` untuk Wi-Fi tepercaya. Tanpa opsi itu aplikasi hanya mendengarkan di laptop.

```powershell
powershell.exe -NoProfile -File .\start-qr-order.ps1 -Phone
```

1. Di laptop buka [panel QR](http://127.0.0.1:3001/?screen=qr), pilih meja aktif dan pindai QR dengan kamera HP pada Wi-Fi yang sama. Alamat HP mengikuti IP laptop saat server dimulai. Jika IP berubah, mulai ulang server web dan cetak ulang QR yang memakai IP lama.
2. Pilih menu dan kirim pesanan. Tunjukkan kode delapan karakter kepada kasir. Untuk take away, nomor antrean muncul setelah pelunasan.
3. Buka [kasir](http://127.0.0.1:3001/?screen=cashier) di laptop dengan akun `cashier1`. Cocokkan kode dan total. Catat uang yang diterima atau persetujuan transaksi dari mesin EDC. Konfirmasi hanya jika dana sudah diterima.
4. Buka [layar dapur](http://127.0.0.1:3001/?screen=kds) di profil browser terpisah dengan akun `kitchen1`. Ubah status saat mulai memasak, siap saji dan selesai. Akun `admin` dapat membuka kedua layar.

Pesanan tersimpan di PostgreSQL. Gunakan data uji terpisah untuk latihan. Jangan membuka server HTTP lokal ke internet. Hindari mencampur transaksi latihan lama dengan pembukuan outlet.

## Produksi

Siapkan database, Redis, akun staf per outlet, katalog, alamat publik HTTPS dan rahasia sesuai [panduan deployment](docs/Keamanan_QR_Order.md). Periksa menu, harga, pajak, biaya layanan, status buka dan daftar meja dari migrasi awal sebelum menerima pelanggan. Pertahankan riwayat transaksi. Tinjau referensi lama berawalan `DEMO-` secara terpisah.

Pilih profil `prod` dan `QRIS_MODE=DISABLED` untuk pembayaran di kasir saja. Untuk QRIS gunakan `prod` dengan `QRIS_MODE=LIVE`, kredensial merchant produksi dan webhook. Profil `sandbox` hanya untuk uji integrasi terpisah. Build Flutter produksi dari `mobile` dengan `flutter build web --no-web-resources-cdn` tanpa izin HTTP LAN. Sajikan hasil build dan proxy `/api/v1` lewat HTTPS.

## Penerapan checklist backend dan database

- **JWT dan sesi (14, 18, 19, 29)** — `POST /api/v1/auth/login` mengeluarkan token. Flutter menyimpannya melalui secure storage jika tersedia dan memeriksanya lewat `GET /api/v1/auth/me` saat dibuka kembali. `POST /api/v1/auth/logout` mencabut sesi di server. Jika offline, aplikasi menghapus sesi lokal. Token berakhir setelah satu jam secara default. Pada profil `local` tanpa `JWT_SECRET`, backend membuat kunci sementara saat startup sehingga restart mengakhiri sesi lama.
- **Hak akses dan kueri (10, 22, 31, 34, 40)** — Server memeriksa sesi, akun aktif, dan pasangan peran–outlet dari PostgreSQL dengan satu kueri terparameterisasi. Untuk pembayaran dan status pesanan, outlet berasal dari pesanan dan identitas petugas berasal dari sesi. Respons 401 meminta login ulang dan 403 berarti akses ditolak.
- **Pembatasan login (1, 12, 21, 35)** — Batas per menit adalah 6 permintaan per username dan 30 per alamat IP yang terlihat oleh backend. Redis memperbarui penghitung dan TTL secara atomik. Saat Redis tidak tersedia, tiap proses memakai penghitung lokal. Respons 429 menyertakan `Retry-After`.
- **Akun staf dan pembayaran** — Kredensial bawaan dinonaktifkan setelah migrasi di semua profil. API menyampaikan ketersediaan QRIS lewat `qrisEnabled`. Pelunasan hanya melalui staf berwenang atau hasil verifikasi Midtrans.

## Verifikasi

Jalankan `mvn test` dari `backend`, `flutter analyze` dan `flutter test` dari `mobile`, serta `npm run build` dari `customer-web`. Untuk integrasi jalankan `powershell.exe -NoProfile -File .\backend\test-security.ps1` dari akar proyek. Tambahkan `-Browser` untuk Playwright setelah membangun Flutter web. Gunakan port 3001, 5173 dan 18089 yang kosong. Skrip membuat database dan sandi sementara.
