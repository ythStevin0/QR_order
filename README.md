# QR_order
Pemesanan Meja &amp; Take Away

## Backend lokal di Windows

Untuk instalasi Podman yang memakai PostgreSQL di port 5433 dan Redis di port 6379, jalankan dari akar proyek.

```powershell
powershell.exe -NoProfile -File .\backend\start-local.ps1
```

Skrip memilih `qrorder-local-5433` jika tersedia atau `qrorder-pg-5433` pada instalasi lama. Gunakan hanya satu server PostgreSQL untuk satu volume data. Skrip memeriksa port dan menjalankan profil `local` dengan pembayaran simulasi. Cek [kesehatan backend](http://127.0.0.1:8080/actuator/health). Tanpa profil lokal, Spring memerlukan keystore TLS dan kredensial lingkungan yang sesuai.

## Login staf dan akses per outlet

Untuk demo, aktifkan PostgreSQL dan Redis lalu tetapkan `$env:SPRING_PROFILES_ACTIVE='local'` di PowerShell sebelum menjalankan `mvn spring-boot:run` dari `backend`. Compose memerlukan `DB_PASS` dan `REDIS_PASSWORD`. Ekspor nilai yang sama ke proses Spring Boot. File `.env` Compose tidak otomatis dibaca Maven. Jangan mengganti sandi volume PostgreSQL yang sudah ada hanya dengan mengubah variabel.

Flyway V13 menambahkan proteksi pesanan. Perbarui web dan Flutter bersamaan dengan backend. Dari `mobile`, jalankan `flutter pub get` dan `flutter build web --no-web-resources-cdn`. Dari `e2e`, jalankan `node script-serve-flutter.mjs`. Buka [login staf](http://127.0.0.1:3001/?screen=kds). Lihat [panduan keamanan dan pengujian](docs/Keamanan_QR_Order.md) untuk profil sandbox dan produksi.

Akun demo outlet 1 menggunakan password `admin123`. Gunakan username saat masuk.

| Username | Peran | Akses |
| --- | --- | --- |
| `admin` | Admin | Pesanan outlet, kasir, dan layar dapur |
| `cashier1` | Kasir | Daftar pesanan dan konfirmasi pembayaran tunai atau EDC |
| `kitchen1` | Dapur | Antrean dapur dan perubahan status dari mulai memasak sampai selesai |

Pelanggan dapat [memesan di Meja 05](http://localhost:3001/?outlet=1&table=05) atau memilih [take away](http://localhost:3001/?outlet=1&type=takeaway) tanpa login. Untuk pembayaran di kasir, cocokkan kode delapan karakter dan total pesanan sebelum mengonfirmasi. Pencatatan EDC memerlukan persetujuan dari mesin EDC terlebih dahulu.

## Penerapan checklist backend dan database

- **JWT dan sesi (14, 18, 19, 29)** — `POST /api/v1/auth/login` mengeluarkan token. Flutter menyimpannya melalui secure storage jika tersedia dan memeriksanya lewat `GET /api/v1/auth/me` saat dibuka kembali. `POST /api/v1/auth/logout` mencabut sesi di server. Jika offline, aplikasi menghapus sesi lokal. Token berakhir setelah satu jam secara default. Pada profil `local` tanpa `JWT_SECRET`, backend membuat kunci sementara saat startup sehingga restart mengakhiri sesi lama.
- **Hak akses dan kueri (10, 22, 31, 34, 40)** — Server memeriksa sesi, akun aktif, dan pasangan peran–outlet dari PostgreSQL dengan satu kueri terparameterisasi. Untuk pembayaran dan status pesanan, outlet berasal dari pesanan dan identitas petugas berasal dari sesi. Respons 401 meminta login ulang dan 403 berarti akses ditolak.
- **Pembatasan login (1, 12, 21, 35)** — Batas per menit adalah 6 permintaan per username dan 30 per alamat IP yang terlihat oleh backend. Redis memperbarui penghitung dan TTL secara atomik. Saat Redis tidak tersedia, tiap proses memakai penghitung lokal. Respons 429 menyertakan `Retry-After`.
- **Migrasi dan akun demo (37, 49)** — Seeder kasir hanya aktif di profil `local`. Saat migrasi di luar profil tersebut, backend menonaktifkan akun staf dengan hash demo bawaan dan mencabut sesinya. Siapkan staf produksi dengan kredensial unik. Pembayaran QRIS memakai Midtrans di luar demo.

Jalankan `mvn test` dari `backend` serta `flutter analyze` dan `flutter test` dari `mobile`. Untuk Playwright, gunakan backend dengan database uji. Tetapkan `BACKEND_PORT` jika port berbeda dari 8080, lalu jalankan `npm test` dari `e2e`. Pengujian ini membuat pesanan dan mengubah statusnya.
