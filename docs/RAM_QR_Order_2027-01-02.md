# Pengukuran RAM QR Order

**2 Januari 2027 · Windows, Podman/WSL, PostgreSQL 16.15, Redis 7, Java 21, Flutter Web**

Dalam lima gelombang uji kapasitas, seluruh **750 pesanan** tersimpan. Puncak RAM PostgreSQL naik dari 52,1 ke 54,6 MiB saat beban naik dari 50 ke 250 permintaan. Pada rentang yang sama, puncak RAM Java naik dari 417,8 ke 508,1 MiB dan waktu respons p95 bertambah dari 0,61 ke 3,26 detik. Hasil ini belum menunjukkan kebutuhan akan PgBouncer untuk satu proses API lokal.

## Empat kondisi yang diuji

Semua angka RAM komponen memakai MiB. Tabel menunjukkan **puncak sampel setiap komponen**. Puncak tiap komponen bisa terjadi pada waktu berbeda. RAM laptop mencakup Windows, WSL, proses uji, dan aplikasi lain. Jangan menambahkan kolom komponen ke total laptop.

| Kondisi | Pesanan tersimpan | PostgreSQL | Java | Web Node.js | Redis | Laptop (GiB) | CPU laptop rata-rata | p95 sukses |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1. PostgreSQL saja | — | 30,8 | — | — | — | 11,83 | 8,9% | — |
| 2. Semua layanan | — | 44,7 | 418,8 | 53,1 | 4,4 | 12,67 | 13,2% | — |
| Lab sebelum beban | — | 51,4 | 391,9 | 53,9 | 4,9 | 12,68 | 7,0% | — |
| 3. Beban 50 | 50/50 | 52,1 | 417,8 | 54,9 | 4,3 | 12,70 | 23,9% | 0,61 dtk |
| 3. Beban 100 | 100/100 | 52,9 | 437,1 | 56,4 | 4,2 | 12,67 | 24,0% | 1,20 dtk |
| 4. Stres 150 | 150/150 | 53,2 | 460,9 | 59,9 | 4,1 | 13,04 | 29,1% | 1,69 dtk |
| 4. Stres 200 | 200/200 | 53,7 | 490,8 | 62,0 | 4,5 | 12,91 | 28,6% | 2,34 dtk |
| 4. Stres 250 | 250/250 | 54,6 | 508,1 | 65,3 | 4,3 | 12,89 | 29,4% | 3,26 dtk |
| Setelah jeda | — | 55,0 | 471,3 | 64,8 | 4,7 | 12,73 | 6,8% | — |

Median RAM PostgreSQL saat sendiri adalah **30,6 MiB**. Dengan seluruh layanan aktif, mediannya **41,7 MiB** dan median Java **379,4 MiB**. Pengukuran sekitar 72–80 detik setelah gelombang terakhir masih mendapati 4 koneksi aplikasi, tanpa kueri aktif pada sampel akhir. Median PostgreSQL saat itu 54,6 MiB. Waktu observasi ini belum cukup untuk menyimpulkan kebocoran memori.

## Perbedaan batas IP asli dan pengujian kapasitas

Server web mengirim semua permintaan dari satu alamat lokal. API asli membatasi pembuatan pesanan menjadi **20 per IP per menit**. Dua gelombang awal diberi jeda lebih dari 60 detik. Jumlah pesanan berhasil dicocokkan dengan pertambahan baris di PostgreSQL.

| API asli | Tersimpan | HTTP 429 | Puncak PostgreSQL | Puncak Java | p95 sukses |
|---|---:|---:|---:|---:|---:|
| 50 permintaan | 20 | 30 | 48,0 MiB | 430,4 MiB | 0,64 dtk |
| 100 permintaan | 20 | 80 | 49,8 MiB | 415,4 MiB | 0,65 dtk |

Untuk mengukur transaksi yang benar-benar masuk, hanya salinan backend sementara di loopback yang memakai kuota 1.200 pembuatan pesanan per menit. Aplikasi asli tetap memakai batas 20. Pengukuran lab dimulai setelah 5 pesanan pemanasan. Cek akhir menemukan 795 pesanan unik berstatus menunggu pembayaran (40 awal + 5 pemanasan + 750 uji) dan 1.590 baris item. PostgreSQL melaporkan 0 deadlock dan 0 file sementara pada database uji. Pemeriksaan kesehatan API lulus sebelum semua layanan uji dihentikan.

## Cara pengukuran dan batas interpretasi

- **Isolasi.** Uji memakai PostgreSQL dan Redis sementara pada mesin yang sama. Flyway memigrasikan database kosong ke V15 saat API pertama kali menyala. Koneksi dari Windows ke Podman melalui tunnel lokal. Tidak ada pembayaran atau penulisan ke database operasional.
- **Kondisi normal.** Server web lokal menyajikan Flutter Web. Klien HTTP mengambil halaman, berkas JavaScript, outlet, menu dan meja sebelum pengukuran 16 detik. Idle PostgreSQL diukur selama 12 detik sebelum migrasi. RAM browser dan HP tidak diukur sebagai komponen aplikasi.
- **Beban.** Setiap klien mengirim satu `POST /api/v1/orders` melalui web lokal dengan kunci idempotensi dan token unik. Tiap pesanan bawa pulang berisi dua baris item. Gelombang dimulai bersama, satu kali per tingkat. Jeda antartingkat minimal 5 detik. p95 adalah waktu yang mencakup 95% permintaan berhasil, termasuk biaya klien HTTP lokal.
- **Konfigurasi.** Profil lokal memakai HikariCP maksimal 4 koneksi, minimal 1 siaga dan batas waktu menganggur 60 detik. Kedua proses Java dijalankan bergantian dengan `-Xms32m -Xmx256m -XX:ActiveProcessorCount=4`. Batas 256 MiB hanya berlaku pada heap. JVM juga memakai memori untuk kelas, kompilasi, thread dan komponen native. Peluncur biasa bisa menunjukkan angka berbeda.
- **Sampel.** Windows dan proses dicatat sekitar 200 ms sekali, kontainer sekitar 250 ms. Untuk gelombang HTTP, jendela pengukuran berakhir 550 ms setelah respons terakhir. RAM kontainer dihitung dari `memory.current − inactive_file`. CSV juga memuat nilai penuh PostgreSQL termasuk cache. RAM proses menggunakan working set Windows. Kolom koneksi hanya tersedia saat pemantau sesi berjalan kontinu di uji kapasitas dan tidak menghitung sesi pemantau. Proses pemantau juga memakai sedikit RAM di kontainer.
- **Batas kesimpulan.** Uji ini mengukur lonjakan singkat pada alur pembuatan pesanan. Sampel dapat melewatkan puncak yang sangat singkat. Belum menguji jam sibuk berkepanjangan, transaksi pembayaran, dapur, atau banyak replika API. Kenaikan waktu respons perlu ditelusuri dengan waktu tunggu pool serta latensi SQL sebelum menaikkan jumlah koneksi.

[Sampel pengukuran per kondisi (CSV)](RAM_QR_Order_2027-01-02.csv)
