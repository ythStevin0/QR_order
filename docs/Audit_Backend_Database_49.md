# QR Order — Status 49 topik backend dan database

> **Catatan setelah audit** — Dokumen ini mencatat kondisi awal. Implementasi perbaikan lima temuan, perubahan API dan pengujian setelah commit tersebut dijelaskan dalam [panduan keamanan](Keamanan_QR_Order.md).

16 Desember 2026 · Branch `role-based-auth` · Commit `36b5e90`

**Keputusan rilis — gunakan untuk demo lokal dengan data uji. Tunda penggunaan publik dan transaksi nyata.** QRIS masih simulasi. Verifikasi pembayaran, pembatasan akses pesanan pelanggan, dan pemisahan konfigurasi produksi perlu diselesaikan lebih dulu.

## Posisi terhadap rencana proyek

Mengacu pada [kriteria fase di PRD](../PRD_QR_Order_v2.md#L577), sebagian besar fondasi fase 0 sudah ada. Flyway, indeks, riwayat status, perhitungan harga di server dan penguncian versi pesanan sudah diterapkan. Pengujian integrasi PostgreSQL dengan Testcontainers dan ketahanan terhadap permintaan bersamaan masih perlu dibuktikan.

Fitur fase 1 sudah mencakup pemesanan di meja dan bawa pulang, layar dapur, serta perubahan status melalui SSE. Beberapa fitur fase 2 sudah hadir lebih awal, termasuk akses staf per outlet, pencatatan tunai dan EDC, Redis dan paginasi berbasis kursor. Belum ada bukti pilot satu outlet dengan QRIS nyata dan pengukuran selama dua minggu.

**Batas pemeriksaan.** Hasil `mvn -B test` di `backend` yang tersimpan di `target/surefire-reports` pada 16 Desember pukul 10.52 WIB mencakup 13 kelas, 52 tes lulus, 0 gagal, 0 galat dan 0 dilewati. Tes mencakup unit dan Spring MVC dengan dependensi tiruan. Testcontainers tercantum dalam `pom.xml` tetapi belum dipakai di tes yang ditemukan. Pemeriksaan ini tidak menjalankan Playwright, uji beban, pengujian keamanan aktif, integrasi PostgreSQL/Redis nyata atau verifikasi infrastruktur produksi.

## Prioritas sebelum menangani transaksi nyata

| Urutan | Temuan dan dampak | Kriteria selesai |
|---|---|---|
| 1 | **QRIS simulasi bisa mengubah status pesanan.** [Layanan pembayaran](../backend/src/main/java/com/qrorder/payment/application/PaymentServiceImpl.java#L108) menerima status tanpa memeriksa tanda tangan atau mencocokkan nominal dari penyedia. Aplikasi [web](../customer-web/src/api/client.ts#L165) dan [Flutter](../mobile/lib/features/customer/services/customer_api_service.dart#L320) memicu simulasi. | Nonaktifkan simulasi di luar profil pengembangan. Verifikasi keaslian, referensi, nominal, dan status melalui penyedia. Uji bahwa notifikasi tidak sah tidak mengubah pesanan. Jika memilih Midtrans, ikuti [panduan autentikasi notifikasi](https://docs.midtrans.com/docs/https-notification-webhooks). |
| 2 | **Notifikasi terlambat dapat membatalkan pesanan lunas.** Pembayaran tunai atau EDC bisa menyisakan QRIS lama yang tertunda. [Penanganan kedaluwarsa](../backend/src/main/java/com/qrorder/payment/application/PaymentServiceImpl.java#L128) mengubah status pesanan, sedangkan [aturan transisi](../backend/src/main/java/com/qrorder/ordering/domain/OrderStatus.java) mengizinkan pembatalan setelah lunas. Ini risiko dari pembacaan kode, belum direproduksi. | Pisahkan status tiap upaya pembayaran dari status pesanan. Uji QRIS kedaluwarsa setelah pelunasan di kasir, callback berulang, dan dua pembayaran bersamaan. Pastikan pelunasan tetap sah, dengan satu nomor antrean dan satu peristiwa pembayaran. |
| 3 | **Akses pelanggan bergantung pada UUID.** [Aturan akses](../backend/src/main/java/com/qrorder/shared/config/SecurityConfig.java#L48) membuka detail, aliran status dan pembuatan QRIS berdasarkan ID pesanan. [Respons detail](../backend/src/main/java/com/qrorder/ordering/api/dto/OrderResponse.java) mencakup nama dan catatan. Jika ID tersebar, tidak ada pemeriksaan pemilik tambahan. | Gunakan sesi tamu atau token terbatas per pesanan. Minimalkan data respons. Uji bahwa pelanggan lain tidak dapat membaca atau mengubah pesanan tersebut. Lihat [OWASP API1](https://owasp.org/API-Security/editions/2023/en/0xa1-broken-object-level-authorization/). |
| 4 | **Konfigurasi demo masih bercampur dengan konfigurasi umum.** Migrasi V8 dan V10 membuat atau mengatur akun demo tanpa pembatasan profil. [Compose](../compose.yaml) memublikasikan port basis data dan Redis ke host. [Konfigurasi backend](../backend/src/main/resources/application.yml) punya nilai bawaan untuk akses basis data. | Cek dan nonaktifkan akun demo pada DB tujuan melalui prosedur migrasi yang aman. Wajibkan rahasia khusus produksi, batasi jaringan DB/Redis dan verifikasi HTTPS. Jangan mengubah migrasi yang sudah diterapkan. Lihat [OWASP REST Security](https://cheatsheetseries.owasp.org/cheatsheets/REST_Security_Cheat_Sheet.html). |
| 5 | **Beban endpoint publik belum dibatasi secara merata.** Pembatas permintaan hanya dipakai saat login. Jumlah item, kuantitas maksimum, panjang catatan, ukuran JSON, dan koneksi SSE perlu batas eksplisit. | Tentukan kuota sesuai beban outlet, uji respons 413 atau 429 sesuai kasus, dan pastikan dapur tetap dapat menerima pembaruan. Lihat [OWASP API4](https://owasp.org/API-Security/editions/2023/en/0xa4-unrestricted-resource-consumption/). |

## Pemetaan 49 topik

| Ada | Sebagian | Belum | Perlu verifikasi | Opsional | Total |
|---:|---:|---:|---:|---:|---:|
| 10 | 21 | 3 | 9 | 6 | 49 |

**Ada** berarti mekanisme utama terlihat di kode atau konfigurasi. **Sebagian** berarti cakupannya masih terbatas. **Belum** berarti implementasi yang dimaksud tidak ditemukan di repositori. **Perlu verifikasi** berarti hasil bergantung pada lingkungan atau pengukuran. **Opsional** berarti arsitektur saat ini dapat memenuhi kebutuhan tanpa teknologi tersebut. Nomor mengikuti daftar awal, termasuk topik yang berulang. Jumlah ini tidak mengukur persentase keamanan.

| No. | Topik | Status | Bukti atau batasan |
|---:|---|---|---|
| 1 | Rate limiting | Sebagian | `AuthController` membatasi login per menit sebanyak 6 per nama pengguna dan 30 per IP, dengan 429 dan `Retry-After`. Redis memakai operasi atomik dan ada cadangan lokal. Endpoint publik lain belum memakai pembatas ini. |
| 2 | Caching | Ada | `CatalogServiceImpl` menyimpan menu aktif per outlet di Redis selama 10 menit. `RedisConfig` menangani kegagalan baca cache. |
| 3 | Load balancing | Opsional | Tidak ada konfigurasi beberapa replika. Sebelum menambah replika, atur distribusi peristiwa SSE yang saat ini hanya berada di satu proses. |
| 4 | Reverse proxy | Sebagian | Vite dan `e2e/script-serve-flutter.mjs` meneruskan permintaan lokal. Konfigurasi proxy produksi untuk HTTPS dan SSE belum terlihat. |
| 5 | API gateway | Opsional | Satu backend Spring Boot menangani rute dan otorisasi. Belum ada kebutuhan yang terlihat untuk gateway terpisah. |
| 6 | CI/CD | Belum | Tersedia perintah tes dan build lokal. Pipeline otomatis untuk menguji dan merilis belum terlihat di repositori. |
| 7 | Docker | Ada | [Containerfile](../backend/Containerfile) membangun image backend dengan pengguna non-root. Compose menjalankan PostgreSQL dan Redis dengan volume serta pemeriksaan kesehatan. Backend dijalankan terpisah. |
| 8 | Kubernetes | Opsional | Tidak ditemukan manifest. Pilot satu outlet belum menunjukkan kebutuhan orkestrasi klaster. |
| 9 | Idempotensi | Sebagian | `OrderServiceImpl` memeriksa hash dan menyimpan respons. Kunci opsional, masa berlaku disimpan tetapi tidak diperiksa saat dibaca. Web dan Flutter membuat kunci baru tiap pemanggilan pembuatan pesanan. Uji pengiriman ulang dan permintaan paralel masih diperlukan. |
| 10 | N+1 query | Sebagian | Dapur memakai `JOIN FETCH` dan baris pesanan memakai `@BatchSize`. Saat membuat pesanan, [menu dicari satu per satu](../backend/src/main/java/com/qrorder/ordering/application/OrderServiceImpl.java#L138). Ambil semua ID berbeda dalam satu kueri. |
| 11 | CORS | Ada | `SecurityConfig` membatasi origin sesuai konfigurasi dan mematikan pengiriman kredensial CORS. Pastikan daftar origin sesuai domain tujuan. |
| 12 | Deadlock dan race condition | Sebagian | Ada `@Version`, respons 409, transaksi dan penguncian penghitung harian. Perlu uji saat dua transaksi membuat penghitung pertama pada hari yang sama. |
| 13 | Timeout | Sebagian | Konfigurasi mencantumkan kueri JPA 5 detik, Redis 2 detik dan waktu tunggu pool 30 detik. Cakupan JDBC, HTTP dan batas total operasi belum terbukti. |
| 14 | JWT | Ada | JWT ditandatangani dan diperiksa masa berlakunya. `StaffSessionRepository` memeriksa sesi aktif, peran dan outlet. Logout mencabut sesi. Tanpa `JWT_SECRET`, kunci berubah saat restart. |
| 15 | Exponential backoff | Belum | Tidak terlihat retry bertahap dengan jitter untuk penyedia pembayaran atau pengiriman outbox. |
| 16 | SSL/TLS | Perlu verifikasi | Konfigurasi lokal memakai HTTP. Sertifikat, terminasi TLS dan pembatasan akses HTTP di lingkungan tujuan belum diperiksa. |
| 17 | Mitigasi DDoS | Sebagian | Ada pembatas login. Kapasitas jaringan dan proteksi dari penyedia hosting belum diverifikasi. |
| 18 | Kebocoran memori | Sebagian | `KitchenServiceImpl` membersihkan koneksi SSE saat selesai, galat atau timeout. Belum ada bukti uji durasi panjang atau batas koneksi aktif. |
| 19 | Log dan pemantauan | Sebagian | Ada ID korelasi, Micrometer dan Prometheus. Profil `json-logging` masih memakai encoder teks biasa di `logback-spring.xml`. Agregasi dan alarm belum terbukti. |
| 20 | Health check | Sebagian | Probe Actuator aktif. `KitchenHealthIndicator` selalu melaporkan UP tanpa memeriksa apakah pembaruan benar-benar sampai ke layar. |
| 21 | Throttling | Belum | Sesuai definisi daftar ini, belum ada mekanisme memperlambat permintaan. Login yang melebihi kuota langsung ditolak dengan 429. |
| 22 | Pencegahan SQL injection | Ada | Jalur yang diperiksa memakai Spring Data JPA, parameter JPQL dan placeholder JDBC. Cakupan terbatas pada kode yang ditinjau. |
| 23 | Message queue | Sebagian | Peristiwa `OrderPaid` disimpan di outbox. Pengiriman langsung memakai peristiwa Spring setelah commit. Belum ada pekerja yang mengirim ulang peristiwa tersimpan. |
| 24 | Environment variables | Ada | Konfigurasi DB, pool, Redis, JWT, port dan CORS dapat diatur lewat lingkungan. Berkas `.env` diabaikan Git. |
| 25 | Transaksi terdistribusi | Sebagian | Transaksi lokal menyimpan perubahan dan outbox. Kesalahan serialisasi peristiwa hanya dicatat. Rekonsiliasi dengan penyedia belum tersedia dan belum ada kebutuhan 2PC yang jelas. |
| 26 | Lonjakan deadlock DB | Perlu verifikasi | Belum ada hasil uji transaksi paralel atau data pemantauan deadlock PostgreSQL. |
| 27 | Kehabisan pool DB | Sebagian | HikariCP membatasi pool ke 10 koneksi secara bawaan dan memberi peringatan jika koneksi dipegang lebih dari 2 detik. Kapasitas saat jam sibuk belum diuji. |
| 28 | gRPC | Opsional | REST dan SSE memenuhi pola komunikasi saat ini. Tidak ada layanan gRPC yang ditemukan. |
| 29 | Pencegahan kredensial tertanam | Sebagian | Ada variabel lingkungan, tetapi akun demo dan nilai bawaan masih ada. Pembatasan profil pada `LocalCashierSeeder` tidak berlaku pada V8 dan V10. |
| 30 | JSON | Ada | Jackson dan DTO menangani permintaan serta respons. `GlobalExceptionHandler` mengembalikan 400 untuk JSON yang gagal dibaca. |
| 31 | Batas payload | Sebagian | DTO login dan EDC memiliki batas. `CreateOrderRequest` dan `OrderItemRequest` belum menetapkan maksimum jumlah item, kuantitas atau panjang catatan. |
| 32 | Fragmentasi indeks | Perlu verifikasi | Perlu statistik ukuran dan penggunaan indeks serta aktivitas pemeliharaan di PostgreSQL tujuan. |
| 33 | Pemeriksaan tipe | Sebagian | Backend Java memakai DTO dan Bean Validation. Daftar item belum mensyaratkan setiap elemen non-null. `PaymentWebhookRequest` mengabaikan properti tak dikenal. |
| 34 | Indeks yang dibutuhkan | Sebagian | V8 memuat indeks antrean dapur dan riwayat pesanan. V12 mengindeks sesi. Belum ada hasil `EXPLAIN ANALYZE` dengan data representatif. |
| 35 | Penulisan map bersamaan | Ada | SSE memakai `ConcurrentHashMap` dan `CopyOnWriteArrayList`. Pembatas lokal memakai `synchronized`. Perlu uji pendaftaran dan pelepasan SSE bersamaan. |
| 36 | Queue | Sebagian | Antrean dapur diurutkan berdasarkan waktu pembuatan. Antrean pekerjaan dengan konsumen dan retry masih terkait kekurangan nomor 23. |
| 37 | Migrasi DB | Ada | [Flyway V1–V12](../backend/src/main/resources/db/migration) dan JPA `ddl-auto: validate` tersedia. Uji migrasi dari DB kosong dan prosedur pemulihan belum dibuktikan. |
| 38 | Kebocoran koneksi DB | Sebagian | JPA, `JdbcTemplate`, batas transaksi dan deteksi HikariCP tersedia. Belum ada pengukuran koneksi setelah beban berkepanjangan. |
| 39 | SQL mentah | Ada | SQL pada `StaffSessionRepository` mengikat nilai lewat parameter. SQL seeder bersifat tetap. Berkaitan dengan nomor 22. |
| 40 | Invalidasi cache | Sebagian | TTL menu 10 menit dan prefiks versi tersedia. Belum terlihat penghapusan langsung saat menu berubah. Harga dan ketersediaan diperiksa lagi saat pembuatan pesanan. |
| 41 | File descriptor | Perlu verifikasi | Perlu data batas proses dan jumlah socket terbuka selama banyak koneksi SSE. |
| 42 | Kehabisan memori | Perlu verifikasi | Belum ada hasil pengukuran heap dan memori kontainer pada beban puncak. |
| 43 | Hambatan I/O disk | Perlu verifikasi | Perlu metrik antrean disk, throughput dan latensi DB pada jam sibuk. |
| 44 | Swap thrashing | Perlu verifikasi | Perlu data tekanan memori dan aktivitas swap dari host tujuan. |
| 45 | Kehabisan port TCP | Perlu verifikasi | Perlu data koneksi keluar, pemakaian ulang koneksi dan jumlah socket saat beban tinggi. |
| 46 | Lonjakan latensi tulis | Perlu verifikasi | Perlu menghubungkan latensi transaksi dengan checkpoint, WAL, backup dan kondisi disk. |
| 47 | Query builder | Opsional | Akses data memakai Spring Data JPA, JPQL dan JDBC. Tidak ditemukan kebutuhan pembangun kueri terpisah. |
| 48 | WebSocket | Opsional | Pembaruan satu arah memakai SSE. Fitur melanjutkan dari `Last-Event-ID` dan penyebaran peristiwa lintas replika belum terlihat. |
| 49 | Seeder | Sebagian | V8–V10 mengisi data awal. Seeder kasir lokal melewati akun yang ada. Data demo dalam migrasi umum perlu dipisahkan dari proses penyiapan produksi. |

## Bukti yang perlu dikumpulkan untuk pilot

1. Jalankan migrasi pada PostgreSQL uji yang kosong, periksa pemisahan akun demo, lalu uji pembuatan pesanan serentak dengan kunci yang sama. Pastikan hanya satu pesanan tercatat dan isi berbeda dengan kunci sama ditolak.
2. Di sandbox penyedia, uji notifikasi valid, tidak valid, berulang, terlambat dan hilang. Pastikan pesanan yang belum dibayar kedaluwarsa otomatis meskipun notifikasi tidak sampai. Saat ini waktu kedaluwarsa QRIS dicatat, tetapi belum terlihat proses otomatis untuk kasus itu.
3. Jalankan empat skenario [Playwright](../e2e/tests/qr-order-flow.spec.ts) pada DB uji terpisah. Tambahkan pengujian isolasi dua pelanggan dan dua outlet. Uji pula pemulihan SSE setelah putus serta perilaku ketika Redis tidak tersedia.
4. Uji beban jam makan dan pemulihan cadangan. Catat waktu dari pembayaran sampai pesanan tampil di dapur, penggunaan pool, koneksi SSE, memori, dan latensi tulis. [Target PRD](../PRD_QR_Order_v2.md#L64) untuk latensi pembayaran ke dapur adalah p95 paling lama 5 detik.
