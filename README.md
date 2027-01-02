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

## Promo otomatis per outlet

Semua pelanggan, termasuk tamu tanpa akun, dapat memperoleh diskon saat makan di tempat atau membeli untuk dibawa pulang. Pelanggan cukup memilih menu. Kuota dihitung per pesanan sehingga orang yang sama bisa memakainya lagi selama syarat terpenuhi. Versi ini belum mendukung voucher pribadi atau kode yang diketik pelanggan.

### Membuat promo dari laptop

1. Jalankan `start-qr-order.bat` dengan kode terbaru. Saat backend mulai, Flyway memasang [V16](backend/src/main/resources/db/migration/V16__outlet_promotions.sql). Daftar promo awal kosong.
2. Masuk ke [Dashboard Admin](http://127.0.0.1:3001/?screen=admin) sebagai admin outlet. Pilih **Kelola Promo → Buat Promo**.
3. Isi nama, persentase diskon, minimum belanja, maksimum potongan per pesanan dan kuota. Pilih **Semua menu** atau **Pilih menu**. Untuk pilihan kedua, hanya harga menu yang dipilih yang masuk perhitungan minimum dan diskon.
4. Periksa anggaran maksimum dan jadwal sesuai waktu perangkat admin. Pilih **Simpan Promo**. Promo otomatis berlaku mulai waktu yang dipilih hingga sebelum waktu selesai. Untuk mengganti syarat, jeda promo lama dengan sakelar lalu buat promo baru.
5. Pindai QR dari HP, lihat syarat di menu, lalu periksa potongan dan total di keranjang. Muat ulang daftar admin setelah pesanan dikirim untuk melihat sisa kuota.

**Contoh untuk jam sepi.** Pilih menu yang marginnya cukup. Tawarkan diskon 10% untuk pembelian menu tersebut minimal Rp30.000, maksimal Rp5.000 per pesanan, dengan kuota 20 pesanan. Biaya potongan paling tinggi Rp100.000. Jika pelanggan membeli makanan yang ikut promo senilai Rp40.000 dan minuman di luar promo Rp10.000, potongannya Rp4.000. Pajak dan biaya layanan dihitung dari Rp46.000 sesuai tarif outlet.

### Saat pelanggan memesan

- Server memilih satu promo dengan potongan rupiah terbesar. Jika sama, promo yang dibuat lebih dulu dipilih. Diskon dibulatkan ke bawah ke rupiah penuh.
- Melihat keranjang tidak mengurangi kuota. Saat pesanan dikirim, server menghitung ulang dan mengambil satu kuota dalam transaksi yang sama. Jika promo atau total berubah, pelanggan perlu memeriksa harga baru dan mengirim ulang.
- Nama promo, potongan dan total tersimpan bersama pesanan. Menjeda promo tidak mengubah tagihan yang sudah dibuat.
- Pesanan yang belum dibayar tetap memakai kuota. Untuk pesanan promo yang ditinggalkan, termasuk bawa pulang, kasir dapat memilih **Batalkan pesanan** setelah memastikan belum ada pembayaran. Sistem menolak pembatalan ini jika ada catatan pembayaran. Pembatalan yang berhasil mengembalikan satu kuota.

### Saat banyak pelanggan memesan bersamaan

Redis membatasi jumlah permintaan yang sedang diproses sebelum backend meminjam koneksi PostgreSQL. Daftar promo publik, perhitungan harga dan pengiriman pesanan memakai slot bersama di semua outlet dan replika API. Semua keranjang melalui pemeriksaan ini karena server menentukan promo dari isi pesanan.

| Profil | Total slot | Boleh lihat promo atau hitung harga saat | Koneksi HikariCP per proses |
|---|---:|---:|---:|
| Lokal | 3 | 0–1 slot terpakai | 4 |
| Produksi | 6 | 0–4 slot terpakai | 10 |

Satu slot terakhir diprioritaskan untuk mengirim pesanan. Atur variabel lingkungan `CHECKOUT_SLOTS` secara konsisten di semua replika yang memakai Redis dan database yang sama. Nilai minimum 1 memberi satu slot bersama tanpa prioritas. Nilai bawaan perlu dievaluasi dengan beban outlet. Kasir, dapur, pembayaran dan admin tidak mengambil slot ini.

- Redis menjalankan pemeriksaan dan `INCR` secara atomik. Setelah transaksi berhasil atau gagal, backend melepas token miliknya dan menjalankan `DECR`. Token yang ditinggalkan proses kedaluwarsa dalam 60 detik. Batas transaksi Spring untuk ketiga jalur adalah 15 detik.
- Jika slot penuh atau Redis gagal mengonfirmasi slot, API mengembalikan HTTP 503 dengan `Retry-After: 2`. Tunggu dua detik lalu coba lagi dengan kunci idempotensi yang sama untuk pesanan yang sama. Penolakan ini tidak mengambil kuota promo. Batas per IP tetap berlaku dan memberikan HTTP 429 saat terlampaui.
- PostgreSQL tetap memutuskan siapa yang mendapat sisa kuota. Jika harga berubah, pelanggan meninjau ulang tagihan sebelum memesan. Gangguan Redis saat melepas slot tidak membatalkan hasil transaksi yang sudah tersimpan.
- Pantau metrik Micrometer `qr.checkout.slots.rejected` (penuh), `qr.checkout.slots.unavailable` (gagal mengambil slot) dan `qr.checkout.slots.release.failed` (gagal melepas slot).

Uji integrasi lokal memakai PostgreSQL dan Redis sementara. Dua objek `CheckoutSlots` yang berbagi Redis mencoba menahan 32 slot bersamaan dan berhasil mengambil 3 sesuai batas. Dalam uji terpisah, 16 permintaan checkout melalui MockMvc memperebutkan satu kuota promo dan hanya satu pesanan baru tersimpan. Uji ini memeriksa konsistensi. Kapasitas produksi memerlukan pengukuran beban tersendiri.

## Produksi

Siapkan database, Redis, akun staf per outlet, katalog, alamat publik HTTPS dan rahasia sesuai [panduan deployment](docs/Keamanan_QR_Order.md). Periksa menu, harga, pajak, biaya layanan, status buka dan daftar meja dari migrasi awal sebelum menerima pelanggan. Pertahankan riwayat transaksi. Tinjau referensi lama berawalan `DEMO-` secara terpisah.

Pilih profil `prod` dan `QRIS_MODE=DISABLED` untuk pembayaran di kasir saja. Untuk QRIS gunakan `prod` dengan `QRIS_MODE=LIVE`, kredensial merchant produksi dan webhook. Profil `sandbox` hanya untuk uji integrasi terpisah. Build Flutter produksi dari `mobile` dengan `flutter build web --no-web-resources-cdn` tanpa izin HTTP LAN. Sajikan hasil build dan proxy `/api/v1` lewat HTTPS.

## Penerapan checklist backend dan database

- **JWT dan sesi (14, 18, 19, 29)** — `POST /api/v1/auth/login` mengeluarkan token. Flutter menyimpannya melalui secure storage jika tersedia dan memeriksanya lewat `GET /api/v1/auth/me` saat dibuka kembali. `POST /api/v1/auth/logout` mencabut sesi di server. Jika offline, aplikasi menghapus sesi lokal. Token berakhir setelah satu jam secara default. Pada profil `local` tanpa `JWT_SECRET`, backend membuat kunci sementara saat startup sehingga restart mengakhiri sesi lama.
- **Hak akses dan kueri (10, 22, 31, 34, 40)** — Server memeriksa sesi, akun aktif, dan pasangan peran–outlet dari PostgreSQL dengan satu kueri terparameterisasi. Untuk pembayaran dan status pesanan, outlet berasal dari pesanan dan identitas petugas berasal dari sesi. Respons 401 meminta login ulang dan 403 berarti akses ditolak.
- **Pembatasan login (1, 12, 21, 35)** — Batas per menit adalah 6 permintaan per username dan 30 per alamat IP yang terlihat oleh backend. Redis memperbarui penghitung dan TTL secara atomik. Saat Redis tidak tersedia, tiap proses memakai penghitung lokal. Respons 429 menyertakan `Retry-After`.
- **Akun staf dan pembayaran** — Kredensial bawaan dinonaktifkan setelah migrasi di semua profil. API menyampaikan ketersediaan QRIS lewat `qrisEnabled`. Pelunasan hanya melalui staf berwenang atau hasil verifikasi Midtrans.

## Memori dan kueri PostgreSQL

HikariCP membatasi koneksi **per proses API**. Profil `local` memakai maksimal 4 koneksi, mempertahankan minimal 1 koneksi siaga dan menetapkan `idle-timeout` 60 detik untuk koneksi ekstra. Profil produksi tetap memakai maksimal 10 dan minimal 2. Variabel `DB_POOL_SIZE` mengganti batas maksimum. Saat aplikasi dimulai, Flyway menerapkan [V15](backend/src/main/resources/db/migration/V15__active_kitchen_queue.sql). Pada tabel besar, jadwalkan migrasi di luar jam sibuk karena pembuatan indeks dapat menahan penulisan.

Untuk mengulang pengukuran dari PowerShell, jalankan perintah berikut saat kontainer lokal aktif. [Skrip uji](ops/postgres-plans.sql) memakai tabel sementara dengan struktur V14 atau lebih baru dan mengakhiri transaksi dengan `ROLLBACK`.

```powershell
podman stats --no-stream qrorder-local-5433
podman exec qrorder-local-5433 psql -X -p 5433 -U qrorder -d qrorder -c "SELECT state, count(*) FROM pg_stat_activity WHERE datname=current_database() AND backend_type='client backend' AND pid<>pg_backend_pid() GROUP BY state"
Get-Content -Raw .\ops\postgres-plans.sql | podman exec -i qrorder-local-5433 psql -X -p 5433 -U qrorder -d qrorder
```

Hasil satu pengujian PostgreSQL 16.15 dengan 50.000 pesanan buatan, 500 pesanan aktif dan 150.000 baris item pada 2 Januari 2027.

| Kueri | Sebelum | Sesudah |
|---|---|---|
| Riwayat kasir, 21 baris setelah posisi 40.000 | Predikat `OR` menyaring 40.000 baris dan mengakses 1.298 blok lokal | Kursor `(created_at, id)` masuk ke `Index Cond` pada indeks V8 dan mengakses 6 blok lokal |
| Halaman pertama dapur, 100 pesanan tanpa detail | Indeks lama membaca 500 pesanan lalu mengurutkan dengan 59 kB | Indeks parsial V15 membaca 100 pesanan sesuai urutan tanpa langkah `Sort` |

Jumlah blok diambil dari `Buffers: local hit + read` pada simpul teratas. Hasil dapat berubah menurut data dan cache. Layar dapur tetap menerima seluruh antrean dalam satu respons. Server membaca per 100 pesanan dan mengambil detail per kelompok sehingga tidak memerlukan `DISTINCT` atas gabungan pesanan, item dan outlet. Respons dan objek di Java masih bertambah sesuai jumlah pesanan aktif.

Saat mendiagnosis lonjakan RAM, bandingkan statistik kontainer dan koneksi pada saat sepi dan sibuk. Di mesin uji, kontainer memakai sekitar 33 MB sesaat setelah menyala tanpa API. [PostgreSQL](https://www.postgresql.org/docs/16/runtime-config-resource.html) menghitung `work_mem` per operasi. Pengaturan lokal 4 MB dan `hash_mem_multiplier=2` memberi anggaran dasar 8 MB untuk satu operasi hash. Periksa penggunaan file sementara sebelum mengubah batas ini. Pertimbangkan [PgBouncer](https://www.pgbouncer.org/features.html) jika beberapa proses API menyisakan banyak koneksi menganggur dan totalnya mendekati kapasitas database. Uji kompatibilitas transaksi dan migrasi terlebih dahulu.

## Verifikasi

Jalankan `mvn test` dari `backend`, `flutter analyze` dan `flutter test` dari `mobile`, serta `npm run build` dari `customer-web`. Untuk integrasi jalankan `powershell.exe -NoProfile -File .\backend\test-security.ps1` dari akar proyek. Tambahkan `-Browser` untuk Playwright setelah membangun Flutter web. Gunakan port 3001, 5173 dan 18089 yang kosong. Skrip membuat database dan sandi sementara.
