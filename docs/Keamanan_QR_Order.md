# Keamanan QR Order setelah audit

## Mulai dari Sandbox

1. Di Midtrans Dashboard, periksa label lingkungan sebelum memilih **Settings → Access Keys → Payment**. Jika Signature Secret Key pernah dibagikan, regenerasi di lingkungan asalnya. Bila merchant sudah aktif, koordinasikan pembaruan seluruh penerima webhook dan rekonsiliasi notifikasi tertunda melalui status resmi. Jika kunci tersebut juga pernah menjadi Server Key lama, ganti kredensial API terkait dan cabut yang lama setelah migrasi. Jangan meneruskan kunci yang bocor ke aplikasi ini.
2. Untuk QR Order pilih **Sandbox**. Gunakan Server Key khusus dengan akses pembuatan transaksi QRIS dan pembacaan status. Simpan nilai yang tampil saat pembuatan di pengelola rahasia. Nama kunci, tanggal, status atau Client Key tidak dapat dipakai untuk panggilan API server. Jangan mencabut kunci merchant lain hanya karena namanya terlihat.
3. Sediakan database dan Redis uji terpisah. Atur variabel proses sesuai bagian Lingkungan. Peluncur PowerShell mensyaratkan nama database berakhiran `_sandbox`. Pastikan keystore PKCS12 memiliki sertifikat yang cocok dengan hostname API dan rantai tepercaya. Jangan memakai sertifikat latihan lokal untuk deployment.
4. Dari `backend`, jalankan `mvn package`, lalu `powershell.exe -NoProfile -File .\start-sandbox.ps1`. Ketik kedua kunci Sandbox di prompt tersembunyi. Peluncur memasukkan nilai ke lingkungan proses Java tanpa menulis berkas kredensial. Jalankan di mesin tepercaya. Jangan membagikan dump proses atau XML laporan tes. Tambahkan `-Tunnel` hanya ketika konektor sudah disiapkan.
5. Setelah alamat HTTPS publik siap, tetapkan **Payment Notification URL** ke `https://HOST_API/api/v1/payments/webhook` di Sandbox. Gunakan QRIS uji, cocokkan jumlah dan status di dashboard, serta pastikan hanya satu pembayaran lunas tercatat. Periksa riwayat pengiriman webhook. Uji lokal dengan respons tiruan tidak memvalidasi akun merchant.

## Cloudflare untuk subdomain API khusus

- Jika domain sudah dimiliki, ikuti [Onboard a domain](https://developers.cloudflare.com/fundamentals/manage-domains/add-site/). Audit DNS, termasuk MX dan TXT untuk email, sebelum mengganti nameserver. Jika belum punya domain, lanjutkan pengujian lokal. Jangan publikasikan profil `local`, server LAN, atau Actuator.
- Gunakan mesin khusus yang tepercaya. Jalankan cloudflared pada host yang sama dengan API. Profil `sandbox,tunnel` atau `prod,tunnel` mengikat API ke `127.0.0.1`, mematikan penulisan ulang forwarded headers dan menerima satu IP literal dari `CF-Connecting-IP`. Proses lain di host tersebut juga dapat mengakses loopback. Jangan arahkan proxy lain ke port ini. Pertahankan firewall origin tertutup dari Internet.
- Buat [tunnel yang dikelola lokal](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/local-management/configuration-file/) dan simpan berkas kredensial di luar repositori dengan izin terbatas. Dari akar proyek, ganti ketiga argumen contoh berikut. Gunakan Python 3.11+. Jika CA privat digunakan, tambahkan `--ca-file` dengan jalur sertifikat CA tepercaya.

```powershell
python ops/cloudflare_plan.py api.example.org UUID_TUNNEL C:\private\tunnel.json
cloudflared tunnel --config ops/private/config.yml ingress validate
cloudflared tunnel --config ops/private/config.yml ingress rule https://api.example.org/api/v1/payments/webhook
```

- Generator hanya menulis berkas baru di `ops/private`. Atur port API ke 8080. Tinjau `config.yml` dan `rules.json`. Di dashboard, tambahkan aturan WAF **Block** dan Cache Rule **Bypass cache** menggunakan expression masing-masing. Pertahankan aturan zona lain. WAF berlaku hanya pada subdomain API khusus. Jangan gunakan hostname frontend untuk aturan itu. Periksa Managed Rules, proteksi DDoS, serta aturan lain yang dapat memunculkan challenge interaktif pada webhook. Pertahankan autentikasi tanda tangan dan pemeriksaan status, tanpa aturan skip global.
- Setelah validasi konfigurasi, arahkan DNS subdomain ke tunnel dan jalankan konektor sesuai panduan Cloudflare. Pastikan TLS antara browser, edge, dan origin diverifikasi. Periksa dua IP pelanggan berbeda, kuota per IP, akses SSE tanpa buffering, serta respons privat tanpa cache. Pastikan Actuator tidak dapat diakses lewat tunnel. Simpan ID perubahan DNS dan aturan untuk rollback. Jika perlu, hentikan konektor dan pulihkan hanya aturan serta DNS yang diubah.

## Operasional dan pemulihan

- Spring mengevaluasi metrik per proses setiap sekitar 60 detik. Ambang awal per interval adalah 20 respons 401/403, 10 respons 429, 5 respons 5xx, atau sekali fallback Redis. Log WARN bertanda `SECURITY_ALERT` dan counter `qr.security.alerts` berisi kategori agregat. Hubungkan log ke kanal operator sebelum rilis. Belum ada pengiriman notifikasi eksternal otomatis.
- Gunakan volume terenkripsi dan direktori terbatas di luar Git. Contoh untuk Podman dan PostgreSQL 16 dengan nama default Compose, dari akar proyek. Sesuaikan `--container`, `--user` dan `--database` bila perlu. Pilih nama arsip baru setiap kali.

```powershell
python ops/postgres_backup.py backup D:\backup\order-YYYYMMDD.dump
python ops/postgres_backup.py verify D:\backup\order-YYYYMMDD.dump
```

- Simpan arsip dan checksum di penyimpanan terlindungi terpisah. Verifikasi menggunakan arsip tepercaya saja. Skrip memeriksa SHA-256 dan memulihkan ke kontainer sementara tanpa jaringan, mengecek migrasi V13, indeks pembayaran, duplikasi dan relasi pesanan, lalu menghentikan kontainer. Peran, hak akses, rahasia, Redis dan sertifikat perlu dikelola terpisah. Untuk pemulihan nyata, hentikan penulisan, pulihkan ke database baru, verifikasi migrasi serta transaksi dengan merchant sebelum mengalihkan trafik. Pertahankan database lama untuk rollback. Jadwal backup, retensi, serta target waktu dan kehilangan data memerlukan keputusan operator.
- Tambahkan `-Drill` pada perintah tes integrasi Windows di bawah untuk latihan dengan database sekali pakai, Python 3.11+, dan sertifikat uji PKCS12. Skrip menguji 100 pembacaan outlet melalui empat koneksi HTTPS di loopback. Ini hanya uji beban ringan. Ukur kembali dengan profil trafik toko sebelum menetapkan kapasitas.

## Lingkungan

| Profil Spring | Pembayaran | Pengoperasian |
|---|---|---|
| `local` saja | Tunai dan EDC melalui kasir terautentikasi | HTTP pada 127.0.0.1. Gunakan data uji dan database terpisah. |
| `sandbox` | Midtrans Sandbox | HTTPS dengan kunci sandbox. Pisahkan dari database produksi. |
| `prod` | Kasir dan Midtrans Live, atau kasir saja dengan `QRIS_MODE=DISABLED` | HTTPS dengan kunci produksi. Aktifkan setelah uji sandbox merchant dan persetujuan rilis. |

- Atur `SPRING_PROFILES_ACTIVE` secara eksplisit. Di luar profil lokal, siapkan `DB_PASS` dan `REDIS_PASSWORD` berbeda, masing-masing minimal 16 karakter, serta `JWT_SECRET` acak minimal 32 karakter. Simpan rahasia di pengelola rahasia lingkungan. Jangan menaruhnya di Git.
- Pasang sertifikat dan kunci privat PKCS12 melalui `TLS_KEY_STORE` dan `TLS_KEY_STORE_PASSWORD`. Server memakai TLS 1.2 atau 1.3. Jika browser memakai origin berbeda, isi `APP_CORS_ORIGINS` dengan daftar origin HTTPS tepercaya yang dipisahkan koma. Hindari wildcard. Arahkan `/api/v1` web ke backend HTTPS dan nonaktifkan buffering SSE pada proxy.
- Untuk QRIS Sandbox atau Live, tetapkan `MIDTRANS_SERVER_KEY` dan `MIDTRANS_SIGNATURE_SECRET` sesuai lingkungan merchant. Ambil kedua nilai dari [Access Keys](https://docs.midtrans.com/docs/access-keys). Backend mewajibkan keduanya secara eksplisit. Daftarkan URL notifikasi HTTPS berakhiran `/api/v1/payments/webhook` pada akun merchant. Jangan menyimpan kunci dalam Git, log, kode klien atau riwayat perintah.
- Compose memublikasikan DB dan Redis hanya pada loopback. Periksa pemetaan port kontainer lama secara terpisah. Pastikan sandi aktual pada volume PostgreSQL lama cocok. Gunakan jaringan privat dan koneksi terenkripsi bila DB atau Redis berada di mesin lain.
- Migrasi V8–V10 tetap utuh. Setelah Flyway berjalan pada semua profil, akun admin, dapur dan kasir dengan hash sandi bawaan dinonaktifkan dan sesinya dihapus. Akun yang sandinya sudah berubah dipertahankan. Siapkan staf dengan hash BCrypt unik dan peran per outlet lewat proses administrasi tepercaya sebelum membuka layanan. Periksa juga data katalog contoh.
- Gunakan `start-qr-order.bat` hanya untuk pengembangan di Wi-Fi lokal tepercaya. Build ini mengizinkan HTTP pada origin aplikasi. Hanya port 3001 yang diperlukan HP. Gunakan build standar dan proxy HTTPS di produksi. Untuk Android rilis, tentukan `--dart-define=API_BASE_URL=https://HOST/api/v1`.

## Pembayaran

Backend menghitung nominal, membuat [QRIS Midtrans](https://docs.midtrans.com/reference/qris), dan hanya menerima gambar dari alamat HTTPS Midtrans yang diizinkan. Webhook harus lolos [verifikasi tanda tangan](https://docs.midtrans.com/docs/https-notification-webhooks). Sebelum pelunasan, server mengambil [status resmi](https://docs.midtrans.com/reference/get-transaction-status) dan memeriksa referensi, rupiah, nominal, jenis QRIS, settlement, kode sukses dan hasil pemeriksaan fraud. Status yang belum terkonfirmasi tetap tertunda.

Pembuatan QRIS dan pelunasan memakai kunci baris pesanan. V13 menambahkan indeks unik untuk satu pembayaran berstatus PAID per pesanan. Periksa data ganda sebelum migrasi dan rekonsiliasikan selisih secara manual tanpa menghapus catatan transaksi. Selama QRIS tertunda kasir harus menunggu kepastian dari penyedia. QRIS yang sudah dikonfirmasi kedaluwarsa membatalkan pesanan yang masih menunggu pembayaran, sehingga pelanggan dapat membuat pesanan baru. Notifikasi lama tidak membatalkan pesanan lunas.

Pemeriksaan otomatis memproses sampai 50 QRIS yang melewati batas 15 menit per putaran, dengan jeda 60 detik. Jika penyedia tidak dapat menentukan status, cocokkan referensi pada dashboard merchant sebelum mengambil tindakan. Jangan meminta pembayaran ulang selama status belum jelas. Tidak ada refund otomatis. Transaksi QRIS lama sebelum V13 perlu ditinjau secara terpisah.

## Akses tamu dan kuota

- V14 membuat kode acak per meja. Hanya admin atau kasir di outlet terkait dapat mengambil daftar kode dari `GET /api/v1/outlets/{outlet}/table-codes`. Perbarui semua QR makan di tempat dari panel staf. Jaga panel dan salinan QR agar tidak dibagikan secara massal. Fragmen `#qr=…` berisi kode meja statis, sehingga orang yang menyimpan foto QR masih dapat membuka sesi baru saat meja kosong. Jika perlu verifikasi kehadiran, tambahkan persetujuan staf atau kode sekali pakai.
- Untuk makan di tempat, kirim kode melalui `X-Table-Code` dan token sesi acak 32 byte dalam 64 karakter heksadesimal kecil melalui `X-Order-Token` ke `POST /api/v1/outlets/{outlet}/tables/{meja}/open`. Token disimpan sebagai hash di server. Sesi sementara berumur 15 menit sejak pembukaan terakhir dari sesi yang sama. Permintaan dari sesi lain mendapat HTTP 409. Transaksi pembukaan dan pembuatan pesanan mengunci baris meja yang sama. Pesanan aktif, termasuk pesanan lama, memblokir penggunaan ulang sampai seluruh pesanan meja selesai atau dibatalkan.
- Kirim token sesi yang sama untuk pesanan meja. Take away menggunakan token baru untuk tiap checkout. Kirim `X-Order-Token` dan `Idempotency-Key` pada pembuatan pesanan dan pertahankan pasangan itu untuk percobaan ulang yang sama. Kunci berlaku 24 jam.
- Sertakan `X-Order-Token` pada detail pesanan, aliran SSE dan pembuatan QRIS. Jangan menaruhnya di URL, tangkapan layar, atau log. Akses tamu berlaku 24 jam. Untuk makan di tempat, web menyimpan token di sesi tab bila tersedia. Aplikasi native menyimpan token di memori. Bila sesi hilang atau pesanan dibuat sebelum V13, minta bantuan staf outlet.
- Kasir dan admin dapat membatalkan pesanan meja yang masih menunggu dan belum memiliki catatan pembayaran. Pembatalan memeriksa outlet dan mengunci pesanan bersama jalur pembayaran. Perubahan status mencatat staf yang bertindak. Tidak ada pembatalan otomatis atas pembayaran atau pengembalian uang.
- Maksimum JSON 64 KiB, 50 baris pesanan, 99 unit per baris, nama 100 karakter, nomor meja 20, catatan pesanan 500 dan catatan item 250. Pelanggaran ukuran JSON menghasilkan 413, validasi kolom menghasilkan 400.
- Batas per IP per menit per rute mencakup 20 pembuatan pesanan, 30 pembuatan QRIS, 60 pembukaan SSE, 600 webhook dan 300 permintaan pada rute lain. Login dibatasi 30 per IP dan 6 per username. Kuota terlampaui menghasilkan 429 dengan `Retry-After`. Periksa IP yang benar-benar terlihat server di balik proxy atau Wi-Fi bersama sebelum pilot.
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
