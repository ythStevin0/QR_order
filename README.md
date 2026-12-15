# QR_order
Pemesanan Meja &amp; Take Away

## Login staf dan akses per outlet

Jalankan ulang backend dengan `mvn spring-boot:run` dari folder `backend` setelah PostgreSQL dan Redis aktif. Flyway membuat tabel sesi lewat migrasi V12. Bangun ulang aplikasi dari folder `mobile` dengan `flutter pub get` dan `flutter build web --no-web-resources-cdn`. Dari folder `e2e`, jalankan `node script-serve-flutter.mjs`. Buka [login staf](http://localhost:3001/?screen=kds).

Akun demo outlet 1 menggunakan password `admin123`. Gunakan username saat masuk.

| Username | Peran | Akses |
| --- | --- | --- |
| `admin` | Admin | Pesanan outlet, kasir, dan layar dapur |
| `cashier1` | Kasir | Daftar pesanan dan konfirmasi pembayaran tunai atau EDC |
| `kitchen1` | Dapur | Antrean dapur dan perubahan status dari mulai memasak sampai selesai |

Pelanggan dapat [memesan di Meja 05](http://localhost:3001/?outlet=1&table=05) atau memilih [take away](http://localhost:3001/?outlet=1&type=takeaway) tanpa login. Untuk pembayaran di kasir, cocokkan kode delapan karakter dan total pesanan sebelum mengonfirmasi. Pencatatan EDC memerlukan persetujuan dari mesin EDC terlebih dahulu.

## Penerapan checklist backend dan database

- **JWT dan sesi (14, 18, 19, 29)** — `POST /api/v1/auth/login` mengeluarkan token. Flutter menyimpannya melalui secure storage jika tersedia dan memeriksanya lewat `GET /api/v1/auth/me` saat dibuka kembali. `POST /api/v1/auth/logout` mencabut sesi di server. Jika offline, aplikasi menghapus sesi lokal. Token berakhir setelah satu jam secara default. Tanpa `JWT_SECRET`, backend membuat kunci sementara saat startup sehingga restart mengakhiri sesi lama.
- **Hak akses dan kueri (10, 22, 31, 34, 40)** — Server memeriksa sesi, akun aktif, dan pasangan peran–outlet dari PostgreSQL dengan satu kueri terparameterisasi. Untuk pembayaran dan status pesanan, outlet berasal dari pesanan dan identitas petugas berasal dari sesi. Respons 401 meminta login ulang dan 403 berarti akses ditolak.
- **Pembatasan login (1, 12, 21, 35)** — Batas per menit adalah 6 permintaan per username dan 30 per alamat IP yang terlihat oleh backend. Redis memperbarui penghitung dan TTL secara atomik. Saat Redis tidak tersedia, tiap proses memakai penghitung lokal. Respons 429 menyertakan `Retry-After`.
- **Migrasi dan akun demo (37, 49)** — Seeder kasir untuk profil default atau lokal tidak mengubah akun yang sudah ada. Migrasi lama V8 dan V10 membuat akun admin dan dapur. Ganti kredensial demo sebelum penggunaan di luar lingkungan pengembangan. Gunakan HTTPS, kunci JWT rahasia yang stabil, dan atur `APP_CORS_ORIGINS` untuk origin browser tambahan. QRIS masih simulasi.

Jalankan `mvn test` dari `backend` serta `flutter analyze` dan `flutter test` dari `mobile`. Untuk Playwright, gunakan backend dengan database uji. Tetapkan `BACKEND_PORT` jika port berbeda dari 8080, lalu jalankan `npm test` dari `e2e`. Pengujian ini membuat pesanan dan mengubah statusnya.
