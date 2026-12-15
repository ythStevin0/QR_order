# Dokumen 10: Identifikasi Risiko & Risk Register Proyek

**Nama Proyek:** QR-Order Resto — Sistem Pemesanan Mandiri Berbasis QR Code (Web dan Aplikasi Android)  
**Kelompok:** Quartet  
**Dosen Pengampu:** Taufiqotul Bariyah, S.Kom., M.IM., MCE  
**Program Studi / Institusi:** Universitas Internasional Semen Indonesia (UISI)  
**Repositori Proyek:** [https://github.com/ythStevin0/QR_order](https://github.com/ythStevin0/QR_order)  
**Versi:** 1.1 (Diselaraskan dengan Materi *Identifikasi Risiko Proyek Perangkat Lunak* & Dokumen 7–9)

**Anggota Tim & Peran (Sesuai Dokumen 7):**
1. **Fairuz Taufiqul Hafiz (`3012410004` / FTH)** — *Project Manager*
2. **Raditya Fahrezi Putra Ahsan (`3012410001` / RFA)** — *QA/Tester dan System Analyst*
3. **Novanda Hutomo Syah Putra (`3012410011` / NHS)** — *Arsitektur DB dan UI/UX Designer*
4. **Stevino Adi Nugroho (`3012410047` / SAN)** — *Lead Developer / Backend Developer*

---

## 10.1 Pemahaman Ruang Lingkup & Konteks Studi Kasus (`ythStevin0/QR_order`)

Berdasarkan tahapan proses identifikasi risiko (Memahami Ruang Lingkup → Mengidentifikasi Sumber Risiko → Merumuskan Kejadian Risiko → Mendokumentasikan ke *Risk Register*), berikut ringkasan ruang lingkup aktual proyek yang diselaraskan antara **Dokumen 7–9** dan repositori **GitHub `ythStevin0/QR_order`**:

- **Tujuan & Fitur Utama:** Sistem pemesanan mandiri (*self-order*) untuk skenario **Makan di Tempat (*Dine-In* scan QR meja)** dan **Bawa Pulang (*Take Away* dengan nomor antrean harian)**, dilengkapi antrean **Layar Dapur (*Kitchen Display System / KDS*)** real-time, kasir (**Tunai / EDC**), serta pembayaran **QRIS**.
- **Teknologi & Infrastruktur:** Backend *modular monolith* **Spring Boot 3.4.4 (Java 21)** (`catalog`, `identity`, `kitchen`, `ordering`, `outlet`, `payment`, `shared`), **PostgreSQL 16 + Flyway (`V1`–`V12`)**, **Redis** (*caching* & *rate limiter*), **SSE (`SseEmitter`)**, Web Pelanggan **React 19 + TypeScript + Vite PWA** (`customer-web/`), Aplikasi Pelanggan & KDS **Flutter + Riverpod** (`mobile/`), serta uji E2E **Playwright** (`e2e/`).
- **Durasi, Tim, & Anggaran (Dokumen 7–9):** Durasi **10 minggu (50 hari kerja)** dengan *float* proyek hanya **1 hari** (hari ke-50 sebagai *buffer*), tim **4 mahasiswa** (total estimasi beban **110 dari 200 hari-orang / 880 jam**, di mana `SAN` & `NHS` mencapai utilisasi **100% / 5 hari-orang per minggu** pada fase pengembangan M4–M8), mitra studi kasus **Kiosk Kopi Kontur**, dan **Cost Baseline Rp 53.064.000** (*Contingency Reserve* 10% = **Rp 4.824.000**, biaya tunai domain/VPS/cetak QR = **Rp 360.000**).
- **Pemosisian dalam Manajemen Risiko:** Dokumen ini mencakup tahap **1. *Risk Identification*** dan **2. *Risk Analysis*** (sebelum tahap *3. Risk Response Planning / Strategi Mitigasi Risiko* dan *4. Risk Monitoring & Control*). Seluruh item dirumuskan sebagai **risiko** (kejadian yang berpotensi terjadi di masa depan dengan pola **Penyebab → Kejadian Risiko → Dampak**), bukan *issue* yang sudah terjadi.

---

## 10.2 Proses Identifikasi Risiko (*Analisis Dokumen, Checklist, & SWOT*)

Identifikasi dilakukan menggunakan gabungan teknik: **Analisis Dokumen** (Dokumen 7–9, `PRD_QR_Order_v2.md`, `ALUR_SISTEM.md`, `README.md`, dan kode repo `QR_order`), **Brainstorming** tim 4 peran, **Wawancara/Konsultasi** dengan mitra (Kiosk Kopi Kontur) dan dosen pengampu, **Checklist Analysis**, serta **SWOT Analysis**.

### A. Checklist Analysis (Diadaptasi untuk Proyek `QR-Order Resto`)

| No. | Pertanyaan Identifikasi | Ya/Tidak | Temuan Kondisi Proyek `QR_order` |
|---|---|---|---|
| 1 | Apakah seluruh kebutuhan sistem sudah terdokumentasi dan terkunci? | Tidak | Masih ada pertanyaan terbuka (alur pembatalan/refund, verifikasi QRIS asli vs sandbox, pemisahan peran kasir/dapur) dan potensi *scope creep* ke Fase 2–3. |
| 2 | Apakah setiap anggota memiliki pembagian tugas yang jelas tanpa beban berlebih? | Tidak | RACI sudah jelas, namun `SAN` dan `NHS` menanggung beban 100% (5 hari-orang/minggu) pada Minggu 4–8 (*bottleneck* jalur kritis). |
| 3 | Apakah seluruh teknologi yang digunakan sudah dikuasai tim sepenuhnya? | Tidak | Perlu belajar mandiri & *spike* untuk *Android App Links*, *QRIS sandbox*/FCM, konfigurasi Redis + SSE, serta JMeter/k6 & OWASP ZAP (Dok. 7 §7.2). |
| 4 | Apakah jadwal proyek memiliki kelonggaran (*float*) yang cukup realistis? | Tidak | Jalur kritis berdurasi 49 hari dari 50 hari kerja sehingga *float* hanya **1 hari** (hari ke-50) dan berisiko terbentur UTS/UAS. |
| 5 | Apakah tersedia mekanisme cadangan (*backup*), sinkronisasi, & uji ketahanan DB/cache? | Tidak | Uji integrasi masih memakai H2/lokal dan perlu antisipasi kegagalan koneksi Redis, *proxy* SSE, serta pembersihan pesanan kedaluwarsa. |
| 6 | Apakah sistem sudah memiliki mekanisme keamanan produksi menyeluruh? | Tidak | Webhook masih simulasi (`signatureKey` dev), akun demo (`admin123`) tersimpan di migrasi/seeder dev, dan `JWT_SECRET` produksi wajib diamankan. |
| 7 | Apakah tersedia anggaran cadangan untuk kebutuhan tak terduga & infrastruktur? | Ya | Tersedia *Contingency Reserve* 10% (Rp 4.824.000) dan *Management Reserve* 5% (Rp 2.653.200), namun dana tunai VPS/domain masih terbatas Rp 360.000. |

### B. SWOT Analysis Proyek `QR-Order Resto`

| Faktor | Penjelasan | Kondisi pada Proyek `ythStevin0/QR_order` |
|---|---|---|
| **Strengths** *(Kekuatan internal)* | Keunggulan internal tim dan arsitektur | Pembagian peran & RACI terstruktur (`FTH`, `RFA`, `NHS`, `SAN`), arsitektur *modular monolith* Spring Boot + Flyway + Playwright E2E sudah disiapkan sejak awal, serta tersedia cadangan kapasitas tim 90 hari-orang. |
| **Weaknesses** *(Kelemahan internal)* | Keterbatasan di dalam tim/proyek | Kesenjangan keahlian pada *App Links*, QRIS sandbox, & uji keamanan/beban; beban tinggi 100% pada `SAN`/`NHS` di M4–M8; *float* jadwal hanya 1 hari; dan konfigurasi dev (webhook mock/akun demo) masih perlu pengerasan. |
| **Opportunities** *(Peluang eksternal)* | Dukungan eksternal yang dapat dimanfaatkan | Ketersediaan *sandbox* gratis (Midtrans/Xendit, Firebase, Cloudflare), alat *open source* gratis (PostgreSQL, Redis, k6/JMeter, OWASP ZAP), serta mitra uji langsung (**Kiosk Kopi Kontur**). |
| **Threats** *(Ancaman eksternal)* | Ancaman di luar kendali tim | Gangguan/perubahan API *payment gateway*, ketidakstabilan Wi-Fi outlet saat jam makan, serangan *brute-force/prank order*, dan batas kapasitas VPS *entry-level* saat diakses 100 pengguna serentak. |

---

## 10.3 Template 1 — Daftar Identifikasi Risiko (15 Risiko)

Ketentuan komposisi terpenuhi tepat: **3 Teknis (`R01`–`R03`)**, **3 Manajemen Proyek (`R04`–`R06`)**, **3 SDM (`R07`–`R09`)**, **2 Kebutuhan Pengguna (`R10`–`R11`)**, **2 Keamanan (`R12`–`R13`)**, dan **2 Eksternal (`R14`–`R15`)**.

| ID | Kategori | Risiko | Penyebab | Dampak |
|---|---|---|---|---|
| **R01** | Teknis | Koneksi *real-time* SSE (`SseEmitter` di `/kitchen/stream` & `/orders/{id}/stream`) berpotensi terputus atau cache Redis (`activeMenu`) gagal dideserialisasi saat digunakan. | *Reverse proxy* melakukan *buffering* atau memutus koneksi HTTP panjang, belum adanya *resume* `Last-Event-ID`, jaringan outlet tidak stabil, serta ketidakcocokan format serialisasi DTO Java *record* di `RedisCacheManager`. | Pesanan `PAID` berpotensi terlambat tampil di layar KDS (`> 5 detik`), status tidak terbarui otomatis di HP pelanggan, atau `GET /menu` memicu galat 500 yang mengancam **Milestone M7 & M9**. |
| **R02** | Teknis | Sistem berpotensi menghasilkan pesanan ganda, konflik pembaruan status antrean KDS, atau menumpuknya pesanan `PENDING_PAYMENT` kedaluwarsa. | Pengguna mengetuk tombol bayar berulang kali saat jaringan lambat tanpa pengiriman `Idempotency-Key` konsisten, dua staf menekan tombol status bersamaan tanpa `@Version`, dan belum aktifnya *scheduler* pembatalan QRIS > 15 menit. | Terjadi tagihan atau tiket dapur ganda, nomor antrean *Take Away* berisiko bertabrakan, staf mengalami galat `409 Conflict`, dan melanggar *guardrail metric* (`pesanan ganda = 0`). |
| **R03** | Teknis | Pemindaian stiker QR meja atau tautan *Android App Links* berpotensi gagal mengarahkan pelanggan ke nomor meja yang sesuai. | Domain HTTPS dan berkas `.well-known/assetlinks.json` (WP `1.4.7`) terlambat diverifikasi (**RS-3**), API `BarcodeDetector` tidak didukung semua browser seluler (seperti iOS Safari), atau QR dicetak dengan *quiet zone* sempit/rute *default* statis. | Pelanggan gagal membuka menu sesuai meja tempat duduknya melalui kamera HP, pesanan masuk dengan konteks meja keliru, dan paket kritis WP `1.4.7` & `1.4.3` tertunda (**Milestone M5–M6**). |
| **R04** | Manajemen Proyek | Proyek berpotensi mengalami keterlambatan penyelesaian melewati batas target 10 minggu (hari ke-49/50). | Rangkaian jalur kritis (`1.2.1 → ... → 1.4.1 → ... → 1.5.3 → 1.6.3`) hanya memiliki *float* **1 hari** (hari ke-50), ketergantungan *Finish-to-Start* antar-WP `1.4.x` sangat rapat, serta potensi benturan jadwal UTS/UAS (**RJ-3**). | Tanggal *code freeze* (hari ke-40 / **M7**) terlampaui, durasi pengujian sistem & UAT (`1.5.3`) terpangkas, dan serah terima BAST (**M10**) gagal tepat waktu. |
| **R05** | Manajemen Proyek | Terjadi *scope creep* berupa penambahan fitur Fase 2–3 (manajemen stok bahan, multi-outlet penuh, laporan analitik AI, cetak thermal otomatis) di tengah fase eksekusi. | Masukan tambahan dari mitra studi kasus atau ide pengembangan tim saat demo prototipe dikerjakan tanpa menyaring batas *Out of Scope* (Dokumen 3) dan prosedur *Change Request* formal. | Beban kerja melampaui estimasi **110 hari-orang (880 jam)**, indeks kinerja biaya/jadwal (`CPI`/`SPI`) turun di bawah `0,9` (Dokumen 9 §9.8), dan kualitas fitur wajib (*Must*) menurun. |
| **R06** | Manajemen Proyek | Pengujian UAT bersama mitra studi kasus (Kiosk Kopi Kontur) atau pengadaan item tunai demo (domain, VPS, cetak 10 stiker QR) berpotensi tertunda. | Kesibukan operasional mitra restoran saat jam kerja (**RS-5 / RJ-5**) serta keterlambatan verifikasi iuran anggota sebesar Rp 360.000 (atau opsi skenario hemat Rp 215.000 sesuai Dokumen 9 §9.5). | Verifikasi kebutuhan lapangan pada Minggu ke-9 (**M8–M9**) mundur, penemuan *bug* penggunaan nyata mepet hari presentasi, dan penandatanganan BAST (**M10**) terhambat. |
| **R07** | SDM | *Lead Developer* (`SAN`) dan *UI/UX Designer* (`NHS`) berpotensi mengalami beban kerja berlebih (*bottleneck* & kelelahan) selama Minggu ke-4–8. | Alokasi beban kerja keduanya mencapai kapasitas maksimum **5 hari-orang/minggu** berturut-turut (total masing-masing 33 hari-orang / **66%**) untuk membangun seluruh modul inti `1.4.1–1.4.7` (**RS-1 / RJ-1**). | Penumpukan *pull request* tanpa *code review* menyeluruh, penurunan ketelitian kode, meningkatnya *bug* integrasi Backend–Web–Flutter, dan terhambatnya jalur kritis. |
| **R08** | SDM | Pengembang dan QA berpotensi mengalami hambatan teknis atau keterlambatan penyelesaian modul akibat kesenjangan kompetensi (*skill gap*) lintas *stack*. | Anggota tim perlu waktu belajar mandiri untuk *App Links*, integrasi *QRIS sandbox*/FCM (`1.4.5–1.4.6`), arsitektur Spring Boot–Redis–Flutter, serta QA baru mempelajari JMeter/k6 dan OWASP ZAP pada Minggu 3–4 (Dokumen 7 §7.2). | Durasi riil pekerjaan membengkak melebihi 880 jam pada Cost Baseline, muncul *rework* integrasi, dan cakupan uji beban maupun keamanan (`1.5.3`) menjadi kurang optimal. |
| **R09** | SDM | Anggota tim kunci berpotensi tidak dapat bertugas saat minggu padat atau tim kekurangan variasi minimal 3 perangkat Android 8+ fisik untuk uji QR. | Kendala kesehatan/akademik mendadak (**RS-2**), keterbatasan kepemilikan perangkat Android merek berbeda (**RS-4**), atau kendala konfigurasi lokal (*port* PostgreSQL/Podman & proxy). | Aktivitas pada jalur kritis terhenti sementara, ketidaksesuaian kamera/tampilan di merek ponsel tertentu luput terdeteksi sebelum demo, dan pengujian perangkat tertunda. |
| **R10** | Kebutuhan Pengguna | Alur fitur pemesanan (*Dine-In* vs *Take Away*), batas peran staf (`KITCHEN`, `CASHIER`, `ADMIN`), serta mekanisme bayar kasir berpotensi berubah atau ditafsirkan berbeda. | Beberapa pertanyaan terbuka di `ALUR_SISTEM.md` & `PRD_QR_Order_v2.md` (aturan nama wajib *Take Away*, kebijakan pembatalan/refund, tampilan kasir Tunai/EDC) belum sepenuhnya divalidasi dengan mitra di fase SRS (`1.2.2`). | Antarmuka membingungkan pengguna restoran saat ramai, terjadi ketidakselarasan kontrak API antara Backend dan klien Web/Flutter, serta memicu revisi berulang di Minggu 5–8. |
| **R11** | Kebutuhan Pengguna | Aplikasi berpotensi menerima pesanan iseng/fiktif (*prank order*) atau mengalami kendala kegunaan (*usability*) di area dapur yang bising dan sibuk. | Stiker QR statis di meja dapat difoto dan dipesan ulang dari luar outlet jika tanpa pagar pembayaran di muka, sementara layar KDS belum memiliki peringatan audio/getar memadai (**FR-K6**) bagi staf dapur. | Staf dapur berpotensi menyiapkan pesanan tidak valid atau terlambat menyadari masuknya pesanan `PAID` baru sehingga melampaui target waktu penyajian (*SLA*). |
| **R12** | Keamanan | Sistem berpotensi mengalami manipulasi harga/total dari klien, pemalsuan *webhook* pembayaran QRIS, atau akses lintas-peran/lintas-outlet tanpa izin. | Verifikasi *webhook* pada lingkungan pengembangan masih memakai `signatureKey` simulasi (`PaymentServiceImpl`), `JWT_SECRET` default berpotensi terbawa ke produksi (`README.md`), atau pengecekan `outletId` & peran tidak ketat di server. | Kerugian finansial akibat pesanan berubah menjadi `PAID` tanpa transaksi QRIS sah, kebocoran/perubahan data outlet oleh pihak tidak berhak, dan gagal uji **OWASP Top 10** (`1.5.3`). |
| **R13** | Keamanan | Sistem berpotensi terkena serangan *brute-force* pada endpoint login staf, *flooding* pesanan publik, atau penyalahgunaan akun demo bawaan. | Kredensial demo (`admin`/`kitchen1`/`cashier1` sandi `admin123` di migrasi `V8`/`V10`/`LocalCashierSeeder`) berpotensi lupa diganti saat *deploy*, atau *rate limiter* (`RedisRateLimiter`) menurun ke mode lokal saat Redis mati. | Akun staf kasir/dapur dapat diambil alih pihak luar, performa server dan basis data melambat akibat banjir permintaan otomatis, dan menimbulkan temuan celah keamanan kritis. |
| **R14** | Eksternal | Layanan *payment gateway* pihak ketiga (Midtrans/Xendit) berpotensi mengalami gangguan (*downtime*), latensi tinggi, perubahan API, atau hilangnya *webhook*. | Ketergantungan penuh pada stabilitas infrastruktur serta kebijakan API penyedia eksternal (**RS-6**), dan belum aktifnya *circuit breaker* (Resilience4j) maupun rekonsiliasi status berkala (`PRD` §13.2). | Pelanggan tidak dapat memunculkan kode QRIS saat *checkout* atau saldo sudah terpotong tetapi status pesanan macet di `PENDING_PAYMENT` sehingga tidak masuk ke antrean dapur. |
| **R15** | Eksternal | Koneksi internet Wi-Fi di lokasi mitra restoran berpotensi putus-sambung atau server *VPS entry-level* tidak sanggup melayani lonjakan 100 pengguna serentak. | Kondisi sinyal Wi-Fi lokal Kiosk Kopi Kontur tidak merata di jam ramai dan keterbatasan spesifikasi VPS anggaran hemat (Rp 60.000/bulan pada RAB Dokumen 9) maupun layanan gratis pihak ketiga (Cloudflare/FCM). | Perangkat HP pelanggan gagal mengakses menu, layar KDS menampilkan indikator *"Terputus dari Server"*, dan waktu respons sistem melampaui target penerimaan `< 2 detik` saat uji beban. |

---

## 10.4 Skala, Matriks 5×5, & Template 2 — Penilaian Risiko

Mengacu tepat pada materi kuliah **Skala Probabilitas, Skala Dampak, dan Matriks Risiko 5×5**:
- **Rumus Skor Risiko:** $R = P \times I$ ($P$ = *Probability* 1–5, $I$ = *Impact* 1–5).
- **Kategori Tingkat Risiko (Matriks 5×5):**
  - **Rendah:** Skor **`1 – 7`**
  - **Sedang:** Skor **`8 – 14`**
  - **Tinggi:** Skor **`15 – 25`**

| ID | Risiko | Probability (1–5) | Impact (1–5) | Skor | Level |
|---|---|---|---|---|---|
| **R01** | Koneksi *real-time* SSE terputus atau cache Redis (`activeMenu`) gagal dideserialisasi | 4 *(Tinggi)* | 5 *(Sangat Tinggi)* | **20** | **Tinggi** |
| **R02** | Terjadi pesanan ganda, *race condition* status KDS, atau pesanan kedaluwarsa menumpuk | 3 *(Sedang)* | 5 *(Sangat Tinggi)* | **15** | **Tinggi** |
| **R03** | Pemindaian QR meja / *App Links* gagal mengarah ke meja sesuai | 4 *(Tinggi)* | 4 *(Tinggi)* | **16** | **Tinggi** |
| **R04** | Keterlambatan jalur kritis melewati target 10 minggu (*float* hanya 1 hari) | 4 *(Tinggi)* | 5 *(Sangat Tinggi)* | **20** | **Tinggi** |
| **R05** | *Scope creep* penambahan fitur Fase 2–3 tanpa *Change Request* formal | 3 *(Sedang)* | 4 *(Tinggi)* | **12** | **Sedang** |
| **R06** | Jadwal UAT bersama mitra Kiosk Kopi Kontur atau pengadaan tunai demo tertunda | 3 *(Sedang)* | 3 *(Sedang)* | **9** | **Sedang** |
| **R07** | *Bottleneck* & kelelahan pada `SAN` dan `NHS` akibat beban kerja 100% di M4–M8 | 4 *(Tinggi)* | 4 *(Tinggi)* | **16** | **Tinggi** |
| **R08** | Kesenjangan kompetensi teknis (*skill gap*) pada *App Links*, QRIS, k6, & OWASP ZAP | 3 *(Sedang)* | 4 *(Tinggi)* | **12** | **Sedang** |
| **R09** | Anggota sakit di minggu padat atau kurang dari 3 perangkat Android 8+ uji | 2 *(Rendah)* | 4 *(Tinggi)* | **8** | **Sedang** |
| **R10** | Ketidakjelasan alur *Dine-In* vs *Take Away*, hak peran staf, & pembayaran kasir | 3 *(Sedang)* | 4 *(Tinggi)* | **12** | **Sedang** |
| **R11** | Pesanan fiktif (*prank order*) & kendala *usability* di dapur yang bising | 3 *(Sedang)* | 3 *(Sedang)* | **9** | **Sedang** |
| **R12** | Manipulasi harga/total, pemalsuan *webhook* QRIS, atau celah *RBAC* antar-outlet | 3 *(Sedang)* | 5 *(Sangat Tinggi)* | **15** | **Tinggi** |
| **R13** | Serangan *brute-force* login, *flooding* publik, atau akun demo (`admin123`) terbawa | 2 *(Rendah)* | 5 *(Sangat Tinggi)* | **10** | **Sedang** |
| **R14** | Gangguan, latensi tinggi, atau hilangnya *webhook* penyedia QRIS pihak ketiga | 3 *(Sedang)* | 5 *(Sangat Tinggi)* | **15** | **Tinggi** |
| **R15** | Ketidakstabilan Wi-Fi outlet mitra atau batas kapasitas VPS saat 100 pengguna | 4 *(Tinggi)* | 3 *(Sedang)* | **12** | **Sedang** |

---

## 10.5 Template 3 — Prioritas Risiko

Sesuai template dokumen pada slide (menetapkan **Top 5 Prioritas Risiko Utama** diikuti peringkat lengkap seluruh risiko):

### A. 5 Prioritas Risiko Utama (Sesuai Template Dokumen)

| Prioritas | ID Risiko | Alasan |
|---|---|---|
| **1** | **R01** | Memperoleh skor tertinggi **20 (Tinggi)** dengan *Impact* 5 karena koneksi SSE dan cache Redis merupakan jalur utama pengiriman pesanan lunas ke dapur (KDS) serta penampil status ke HP pelanggan; gangguan di sini menghentikan alur bisnis inti dan memicu HTTP 500 pada katalog menu. |
| **2** | **R04** | Memperoleh skor tertinggi **20 (Tinggi)** dengan *Impact* 5 karena jalur kritis jadwal pada Dokumen 8 hanya menyisakan *float* **1 hari** (hari ke-50); keterlambatan sekecil apa pun pada WP pengembangan langsung menggeser *code freeze* (**M7**) dan menggagalkan BAST (**M10**). |
| **3** | **R03** | Memperoleh skor **16 (Tinggi)** dengan *Probability* 4 karena pemindaian QR dinamis per meja adalah pintu masuk awal seluruh transaksi pelanggan; kegagalan kamera membaca QR atau salah *routing* meja melumpuhkan WP kritis `1.4.7` dan `1.4.3` (**M5–M6**). |
| **4** | **R07** | Memperoleh skor **16 (Tinggi)** karena `SAN` (*Lead Developer*) dan `NHS` (*UI/UX Designer*) menanggung alokasi kerja maksimum **100% (5 hari-orang/minggu)** berturut-turut pada Minggu ke-4 s.d. ke-8 sehingga menjadi titik *bottleneck* paling rawan pada jadwal jalur kritis. |
| **5** | **R02** | Memperoleh skor **15 (Tinggi)** dengan *Impact* 5 karena pesanan ganda, bentrok perubahan status di KDS, atau pesanan gantung langsung merusak integritas data keuangan & operasional outlet serta melanggar *guardrail metric* utama PRD (`pesanan ganda = 0`). |

### B. Peringkat Lanjutan (Prioritas 6 – 15)

| Prioritas | ID Risiko | Skor / Level | Alasan |
|---|---|---|---|
| **6** | **R12** | 15 / Tinggi | *Impact* 5 — pemalsuan *webhook* atau manipulasi harga menyebabkan pesanan masuk dapur tanpa bayar dan menggagalkan audit OWASP Top 10. |
| **7** | **R14** | 15 / Tinggi | *Impact* 5 — ketergantungan pada *payment gateway* eksternal menghentikan *checkout* QRIS jika tidak disiapkan rekonsiliasi & bayar kasir. |
| **8** | **R05** | 12 / Sedang | Penambahan fitur di luar MVP Fase 1 langsung menguras cadangan 90 hari-orang dan menjatuhkan `CPI`/`SPI` di bawah ambang `0,9`. |
| **9** | **R08** | 12 / Sedang | *Skill gap* pada integrasi *App Links*, *QRIS sandbox*, dan k6/OWASP ZAP berpotensi memicu *rework* dan melebihi 880 jam RAB. |
| **10** | **R10** | 12 / Sedang | Ketidakjelasan aturan *Dine-In/Take Away* atau peran kasir/dapur menyebabkan perubahan kontrak API dan antarmuka di tengah proyek. |
| **11** | **R15** | 12 / Sedang | Wi-Fi lokasi demo & kapasitas VPS *entry-level* sering bermasalah di kondisi nyata serta memengaruhi target respons `< 2 detik` (100 pengguna). |
| **12** | **R13** | 10 / Sedang | Probabilitas rendah di lingkungan uji kampus (`P=2`), namun berdampak fatal (`I=5`) jika kredensial demo (`admin123`) terbawa ke rilis publik. |
| **13** | **R06** | 9 / Sedang | Keterlambatan jadwal UAT mitra Kiosk Kopi Kontur berdampak sedang dan dapat diredam dengan jadwal cadangan perwakilan peran. |
| **14** | **R11** | 9 / Sedang | Risiko *prank order* dan notifikasi dapur terlewat tetap penting dikendalikan sebelum uji lapangan agar SLA penyajian terjaga. |
| **15** | **R09** | 8 / Sedang | Probabilitas rendah (`P=2`) dan lebih mudah diredam oleh sisa cadangan kapasitas tim (90 hari-orang) serta pinjaman perangkat lab. |

---

## 10.6 Penjelasan Detail Risiko Prioritas Tertinggi (Pola Penyebab → Kejadian → Dampak)

Mengikuti format **Penjelasan** pada slide materi (hlm. 28–29):

1. **Risiko R01: Koneksi *real-time* SSE terputus atau cache Redis (`activeMenu`) gagal dideserialisasi**
   - **Penyebab:** *Reverse proxy* memutus koneksi HTTP panjang karena *buffering*, jaringan Wi-Fi outlet tidak stabil, belum adanya mekanisme *resume* `Last-Event-ID`, serta ketidaksesuaian serialisasi objek Java *record* pada Redis.
   - **Kejadian:** Layar dapur (KDS) dan halaman pemantau status di HP pelanggan gagal menerima event `PAID`/`PREPARING`/`READY` secara langsung, atau permintaan katalog menu mengembalikan galat 500.
   - **Dampak:** Keterlambatan pemrosesan pesanan di dapur melampaui target ≤ 5 detik dan menghambat kelulusan uji sistem pada **Milestone M7 & M9**.
   - **Probabilitas:** 4 (Tinggi) | **Dampak:** 5 (Sangat Tinggi) | **Skor risiko:** **20 (Tinggi)**.

2. **Risiko R04: Keterlambatan jadwal jalur kritis melewati batas target 10 minggu**
   - **Penyebab:** Urutan aktivitas kritis dari analisis kebutuhan hingga BAST hanya menyisakan **1 hari *float*** (hari ke-50) dan berdekatan dengan periode UTS/UAS akademik.
   - **Kejadian:** Salah satu paket kerja pada jalur kritis (`1.4.1–1.4.7` atau `1.5.3`) mengalami selip durasi lebih dari 1 hari kerja.
   - **Dampak:** Jadwal *code freeze* hari ke-40 bergeser, durasi UAT berkurang drastis, dan penyerahan akhir BAST (**M10**) melampaui batas waktu proyek.
   - **Probabilitas:** 4 (Tinggi) | **Dampak:** 5 (Sangat Tinggi) | **Skor risiko:** **20 (Tinggi)**.

3. **Risiko R03: Pemindaian QR meja / *App Links* gagal mengarahkan ke nomor meja sesuai**
   - **Penyebab:** Keterlambatan konfigurasi domain HTTPS & berkas `assetlinks.json` (WP `1.4.7`), keterbatasan dukungan `BarcodeDetector` di browser tertentu, atau penggunaan nilai meja bawaan statis serta cetak QR ber-*quiet zone* sempit.
   - **Kejadian:** Pelanggan yang memindai QR meja dari kamera HP gagal diarahkan ke halaman menu dengan identitas meja yang benar.
   - **Dampak:** Terjadi kesalahan nomor meja pada pesanan dapur serta tertundanya penyelesaian WP `1.4.7` dan `1.4.3` di jalur kritis (**M5–M6**).
   - **Probabilitas:** 4 (Tinggi) | **Dampak:** 4 (Tinggi) | **Skor risiko:** **16 (Tinggi)**.

4. **Risiko R07: *Bottleneck* & kelelahan pada *Lead Developer* (`SAN`) dan *UI/UX Designer* (`NHS`)**
   - **Penyebab:** Ketergantungan beban pengerjaan 100% (5 hari-orang/minggu berturut-turut) pada dua peran teknis utama di Minggu ke-4 s.d. ke-8 (`1.4.1–1.4.7`).
   - **Kejadian:** Penumpukan tugas *coding* lintas *stack* menyebabkan keterlambatan *pull request*, turunnya fokus, atau keterlambatan *review* kode antaranggota.
   - **Dampak:** Muncul banyak *bug* integrasi menjelang *code freeze* dan seluruh rangkaian jalur kritis pengembangan ikut melambat.
   - **Probabilitas:** 4 (Tinggi) | **Dampak:** 4 (Tinggi) | **Skor risiko:** **16 (Tinggi)**.

5. **Risiko R02: Pesanan ganda, *race condition* status KDS, atau pesanan kedaluwarsa menumpuk**
   - **Penyebab:** Permintaan ulang dari klien tanpa `Idempotency-Key` konsisten, ketiadaan penguncian versi baris (`@Version`) saat dua staf mengubah status bersamaan, dan absennya pembersihan otomatis `PENDING_PAYMENT` > 15 menit.
   - **Kejadian:** Terbentuk lebih dari satu pesanan untuk satu transaksi, dua staf saling menimpa status pesanan, atau pesanan tak dibayar menumpuk di basis data.
   - **Dampak:** Merusak akurasi finansial dan operasional outlet serta melanggar *guardrail metric* utama PRD (`pesanan ganda = 0`).
   - **Probabilitas:** 3 (Sedang) | **Dampak:** 5 (Sangat Tinggi) | **Skor risiko:** **15 (Tinggi)**.

---

## 10.7 Ringkasan Risk Register Lengkap (10 Komponen Materi Kuliah)

Tabel ini melengkapi **10 komponen wajib *Risk Register*** pada materi kuliah (hlm. 26: *Risk ID, Risk Category, Risk Description, Risk Cause, Risk Effect, Probability, Impact, Risk Score, Risk Level, dan Risk Owner* yang dipetakan ke penanggung jawab Dokumen 7: `FTH`, `RFA`, `NHS`, `SAN`). *(Catatan: Strategi respons/mitigasi rinci akan dilanjutkan pada modul berikutnya: **Risk Mitigation Strategy**).*

| Risk ID | Risk Category | Ringkasan Risiko (*Description*) | Penyebab (*Cause*) | Dampak (*Effect*) | P | I | Score | Level | Risk Owner |
|---|---|---|---|---|---|---|---|---|---|
| **R01** | Teknis | Koneksi SSE terputus / galat cache Redis `activeMenu` | Buffering proxy, Wi-Fi labil, serialisasi DTO *record* | Pesanan telat tampil di KDS / galat 500 menu | 4 | 5 | **20** | Tinggi | **SAN** |
| **R02** | Teknis | Pesanan ganda, bentrok status KDS, atau *expired order* | Tanpa `Idempotency-Key`, tanpa `@Version`, tanpa *cleanup job* | Tagihan ganda, konflik status `409`, antrean kacau | 3 | 5 | **15** | Tinggi | **SAN** |
| **R03** | Teknis | Gagal scan QR meja / *App Links* tidak sesuai meja | Telat domain/assetlinks, browser HP, *quiet zone* QR | Pelanggan gagal pesan sesuai meja, M5–M6 mundur | 4 | 4 | **16** | Tinggi | **SAN** |
| **R04** | Manajemen Proyek | Jadwal jalur kritis meleset melewati *float* 1 hari | Ketergantungan rapat WP `1.4.x`, bentrok UTS/UAS | *Code freeze* M7 & serah terima BAST M10 gagal | 4 | 5 | **20** | Tinggi | **FTH** |
| **R05** | Manajemen Proyek | *Scope creep* fitur Fase 2–3 tanpa *Change Request* | Masukan mitra/tim melewati daftar *Out of Scope* | Beban > 880 jam, CPI/SPI < `0,9`, fitur *Must* terancam | 3 | 4 | **12** | Sedang | **FTH** |
| **R06** | Manajemen Proyek | UAT mitra Kiosk Kopi Kontur atau dana tunai demo telat | Kesibukan mitra & telat iuran Rp 360.000 | Uji lapangan M8–M9 mundur, *bug* mepet BAST | 3 | 3 | **9** | Sedang | **RFA** |
| **R07** | SDM | *Bottleneck* & kelelahan `SAN` dan `NHS` di M4–M8 | Beban kerja 100% (5 hari-orang/minggu) beruntun | PR menumpuk, kualitas turun, jalur kritis macet | 4 | 4 | **16** | Tinggi | **FTH** |
| **R08** | SDM | Hambatan teknis akibat *skill gap* lintas *stack* & alat uji | Kurva belajar *App Links*, QRIS/FCM, k6, & OWASP ZAP | Durasi > 880 jam RAB, *rework*, uji `1.5.3` kurang dalam | 3 | 4 | **12** | Sedang | **FTH** |
| **R09** | SDM | Anggota sakit di minggu padat / kurang 3 HP Android uji | Kesehatan/akademik & kurang variasi perangkat fisik | Progres jalur kritis terhenti & layar HP luput teruji | 2 | 4 | **8** | Sedang | **FTH / RFA** |
| **R10** | Kebutuhan Pengguna | Ketidakjelasan alur *Dine-In/Take Away*, peran, & bayar kasir | Pertanyaan terbuka PRD/Alur belum terkunci di SRS | *Mismatch* kontrak API–UI & revisi berulang di M5–M8 | 3 | 4 | **12** | Sedang | **RFA** |
| **R11** | Kebutuhan Pengguna | *Prank order* dari foto QR & *usability* dapur bising | QR terbuka tanpa pagar bayar & KDS tanpa audio alert | Dapur proses order fiktif / telat sadar order baru | 3 | 3 | **9** | Sedang | **NHS** |
| **R12** | Keamanan | Manipulasi harga, *webhook* QRIS palsu, & celah *RBAC* | Webhook simulasi dev, `JWT_SECRET` dev, cek outlet | Kerugian finansial & gagal uji OWASP Top 10 | 3 | 5 | **15** | Tinggi | **SAN** |
| **R13** | Keamanan | *Brute-force* login, *spam* publik, & kredensial `admin123` | Akun demo terbawa rilis & degradasi *rate limiter* | Pengambilalihan akun staf & penurunan performa | 2 | 5 | **10** | Sedang | **RFA** |
| **R14** | Eksternal | *Downtime*, latensi, atau hilangnya *webhook* gateway QRIS | Ketergantungan pihak ketiga tanpa *circuit breaker* | Checkout gagal / bayar terpotong tapi status macet | 3 | 5 | **15** | Tinggi | **SAN** |
| **R15** | Eksternal | Wi-Fi outlet putus-sambung / VPS tidak kuat 100 pengguna | Sinyal lokasi demo & batas VPS Rp 60.000/bulan | HP gagal akses, KDS terputus, respons > 2 detik | 4 | 3 | **12** | Sedang | **SAN / RFA** |
