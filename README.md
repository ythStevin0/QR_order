# QR Order

## Pesanan dari HP dan pembayaran di kasir

### Menjalankan di Windows

1. Sambungkan laptop dan HP ke Wi-Fi tepercaya yang sama. Di File Explorer buka folder `D:\qr_order` dan klik dua kali **`start-qr-order.bat`**.
2. Jika diminta, buat sandi berbeda untuk `admin`, `kitchen1` dan `cashier1` di jendela peluncur. Ketikan disembunyikan. Gunakan minimal 12 karakter dan maksimal 72 byte. Akun yang sudah diatur akan dilewati saat mulai lagi.
3. Tunggu [panel QR](http://127.0.0.1:3001/?screen=qr) terbuka di laptop. Masuk sebagai kasir atau admin. Pilih meja aktif dan pindai QR dengan kamera HP. Biarkan laptop menyala dan jendela peluncur terbuka.

**Untuk berhenti**, selesaikan transaksi yang sedang diproses lalu tekan **Enter** di jendela peluncur. Server web dan backend berhenti. PostgreSQL dan Redis tetap berjalan di Podman. Setelah mengubah kode atau berpindah Wi-Fi, jalankan lagi peluncur. Jika IP laptop berubah, pindai QR baru dan perbarui QR cetak.

Jika HP gagal terhubung, pastikan jaringan mengizinkan komunikasi antarperangkat dan firewall Windows mengizinkan Node.js pada jaringan privat. Alamat `127.0.0.1` hanya untuk laptop. HP menggunakan alamat Wi-Fi laptop pada port 3001. Akses staf dan backend pada port 8080 tetap di laptop.

Peluncur memakai Java 21, Maven, Node.js, Flutter dan mesin Podman yang sudah dikonfigurasi dengan PostgreSQL (`qrorder-local-5433` atau `qrorder-pg-5433`) dan Redis (`qrorder-redis`). Peluncur menyalakan layanan, menyiapkan build lokal, lalu memeriksa halaman web dan API. Bila port 3001 atau 8080 terpakai, tutup server lama lebih dulu.

### Satu sesi untuk setiap meja

Setelah memperbarui backend dan aplikasi, **ganti semua QR makan di tempat yang lama** dengan QR dari panel staf. Nomor seperti `05`, teks `MEJA:1:05` dan URL lama tanpa kode unik tidak dapat membuka meja. Jika kamera bermasalah, staf bisa menyalin tautan lengkap dari panel. Gunakan hanya QR atau tautan untuk meja pelanggan tersebut.

Saat pelanggan membuka QR yang sah, server menahan meja selama 15 menit untuk memilih menu. Membuka lagi dari tab yang sama memperpanjang waktu ini. Jika belum ada pesanan dan waktunya habis, pindai ulang. Setelah pesanan masuk, meja terkunci sampai pesanan selesai atau dibatalkan. Pertahankan tab untuk memantau pesanan. Pelanggan lain di meja yang sama perlu memesan bersama melalui satu HP. Take away tetap terpisah.

Jika ada pesanan meja yang ditinggalkan, kasir harus memastikan belum ada pembayaran sebelum memilih **Batalkan pesanan** dan mengonfirmasi. Sistem menolak jika ada catatan pembayaran. Jangan membatalkan pesanan untuk sekadar memindahkan pelanggan. Foto atau salinan tautan QR dapat digunakan lagi saat meja kosong. QR ini tidak membuktikan kehadiran fisik.

### Menguji alur pesanan

1. Pastikan nomor meja di HP sesuai dengan QR yang dipindai.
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
