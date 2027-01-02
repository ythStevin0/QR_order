# Dokumen 8 (Revisi): Project Schedule, Gantt Chart Aktual & Milestone Plan

**Nama Proyek:** QR-Order Resto — Sistem Pemesanan Mandiri Berbasis QR Code  
**Kelompok:** Quartet (UISI) | **Dosen Pengampu:** Taufiqotul Bariyah, S.Kom., M.IM., MCE  
**Repositori GitHub:** https://github.com/ythStevin0/QR_order  
**Versi:** 2.0 (Diselaraskan dengan riwayat commit & PR GitHub aktual s.d. `07259aa`)  
**Rentang Aktual:** 10 Oktober – 30 Desember 2026 (**12 Minggu Kalender** / 22 commit non-merge, 13 PR tergabung ke `staging` + 7 commit lanjutan hingga `feature/qr-table-session-lock`)

---

## 1. Ringkasan Perubahan dari Gantt Chart Awal (v1.0 → v2.0)

Dokumen 8 v1.0 merencanakan pengerjaan lurus **10 minggu (50 hari kerja)**. Berdasarkan riwayat GitHub `ythStevin0/QR_order`, pelaksanaan aktual mengalami **percepatan konstruksi awal** (backend, React PWA, dan Flutter KDS selesai dalam Minggu 1–2), **jeda akademik** (Minggu 3–6), serta **pergeseran fokus ke keamanan, E2E, session lock meja, dan alur kasir nyata** pada Minggu 7–12.

| ID Perubahan | Work Package Terkait | Rencana Awal (Dokumen 8 v1.0) | Realita di GitHub (`ythStevin0/QR_order`) | Alasan Teknis / *Change Control* (Dok. 8 §8.7) |
|---|---|---|---|---|
| **CR-01** | `1.4.1`, `1.4.2`, `1.4.4` | Backend M3–M4, Web M5, KDS/Kasir M7–M8 | Selesai paralel lebih cepat pada **M1–M2 (12–21 Okt)** melalui PR `#1`–`#10` | Pondasi Spring Boot, React PWA, Flutter KDS, Redis, dan endpoint Tunai/EDC dibangun serentak di awal. |
| **CR-02** | `1.4.3`, `1.4.7` (App Links & APK) | Aplikasi Android pelanggan dengan *App Links* (`assetlinks.json`), login, riwayat, voucher (M6–M7) | Dialihkan ke **Web & Flutter Web** tanpa login pelanggan (`X-Order-Token`) pada **M9–M12** (`247eb4b`, `07259aa`) | Sesuai mitigasi `RJ-2` dan PRD v2 §20 #1: pelanggan cukup scan lewat kamera HP tanpa instal APK; *App Links* native ditunda. |
| **CR-03** | `1.4.5` (Promo & Notifikasi) | Modul promo/voucher & notifikasi selesai di M8 | **Ditunda (Out of Scope MVP)** | Sesuai Dok. 8 §8.7 (*"kurangi fitur berprioritas Should atau Could"*), kapasitas dialihkan ke pengamanan RBAC, Midtrans webhook, dan *session lock* meja. |
| **CR-04** | `1.4.6` (QRIS Sandbox) | Modul QRIS sandbox di M8 | Implementasi backend Midtrans + SHA-512 + rekonsiliasi selesai di **M10 (`15c1b81`, `5a178f7`)**; demo lokal memakai **Kasir Tunai/EDC (`0503dd1`)** | Tanpa akun merchant Midtrans produksi, mode lokal diset `QRIS_MODE=DISABLED` agar transaksi tetap riil melalui kasir, bukan simulasi palsu. |
| **CR-05** | `1.5.2`, `1.5.3` (Pengujian & Keamanan) | Uji unit M5–M8, uji sistem/keamanan M9–M10 | Uji unit/integrasi dimulai sejak M2, lalu diperkuat Playwright E2E di **M7 (`48f742c`)**, uji keamanan Podman & drill 100 request di **M10 (`5a178f7`)**, dan Audit F&B di **M12** | Penambahan cakupan keamanan (OWASP, guest token, rate limit, eksklusivitas meja) membutuhkan siklus hardening tambahan di M10–M12. |
| **CR-06** | `1.6.1`, `1.6.3` (Hosting, APK, BAST) | Hosting HTTPS & APK di M9, BAST di M10 | Tersedia **launcher Wi-Fi lokal 1-klik** (`start-qr-order.bat`, `7ae5647`) serta skrip produksi (`ops/cloudflare_plan.py`, `ops/postgres_backup.py`). Hosting publik & BAST mitra **menyusul pasca-responsi/UAT** | Mengikuti keputusan `Audit_Operasional_FnB.md`: uji terbatas lokal lebih dulu sambil menutup temuan reload Flutter Web & pencarian kasir sebelum rilis ke mitra. |

---

## 2. Pemetaan Kalender Mingguan terhadap GitHub (`10 Okt – 30 Des 2026`)

| Minggu | Rentang Tanggal | Branch / PR Utama di GitHub | Ringkasan Perubahan Nyata |
|---|---|---|---|
| **M1** | 10–16 Okt 2026 | `main`, `staging`, `setup/backend` (PR `#1`–`#4`) | `9841960` Initial commit, `5bcc054` PRD v2, `6086f13` Spring Boot + Flyway `V1–V8`, `e84b9e6` arsitektur fondasi, `9619685` `ALUR_SISTEM.md` + 9 diagram, `f9b0f6e` REST API + webhook + SSE |
| **M2** | 17–23 Okt 2026 | `feature/customer` (PR `#5`–`#6`), `feature/backend-optimizations` (`#7`), `feature/mobile-flutter` (`#8`), `feature/advanced-backend` (`#9`–`#10`) | `62a83d5` & `550e415` React PWA `customer-web/`, `147d7fc` JWT + `V10` + N+1, `ecec711` Flutter KDS, `1742a51` observability + keyset pagination + Redis + `V11`, `5e6cc27` endpoint kasir Tunai & EDC |
| **M3–M6** | 24 Okt – 20 Nov 2026 | *(Jeda commit GitHub)* | Periode akademik & penyusunan dokumen perencanaan/analisis |
| **M7** | 21–27 Nov 2026 | `fix/e2e-playwright-and-kds-sync` (PR `#11`) | `48f742c` Perbaikan bug sinkronisasi KDS, SSE, Redis cache + suite Playwright E2E (`e2e/`) |
| **M8** | 28 Nov – 4 Des 2026 | *(Persiapan UI scan QR)* | Penyempurnaan desain Flutter pelanggan & penghapusan nilai statis |
| **M9** | 5–11 Des 2026 | `feature/ui-scan-qr` (PR `#12`) | `247eb4b` Pembaruan UI Flutter, hapus hardcode Meja 12, QR encoder dinamis, dukungan jaringan lokal |
| **M10** | 12–18 Des 2026 | `remove-unsued-java` (PR `#13`), `role-based-auth`, `feature/security-hardening` | `d6811f0` cleanup; `36b5e90` RBAC per outlet + sesi `V12` + dashboard peran; `15c1b81` & `5a178f7` verifikasi Midtrans QRIS, guest token `V13`, rate limit, `ops/` Cloudflare & backup |
| **M11** | 19–25 Des 2026 | `feature/security-hardening` | `f14e760` Integrasi Podman lokal dengan PostgreSQL port 5433 & Redis |
| **M12** | 26–30 Des 2026 | `feature/production-order-flow`, `feature/run-simple-access`, `feature/qr-table-session-lock` | `0503dd1` Hapus simulasi, alur transaksi nyata kasir; `7ae5647` launcher Wi-Fi lokal `start-qr-order.bat`; `07259aa` `V14` eksklusivitas sesi meja (`FOR UPDATE`), Audit F&B & dokumen responsi |

---

## 3. Gantt Chart Revisi (Aktual 12 Minggu — 10 Okt s.d. 30 Des 2026)

**Legenda:**  
`█` = Dikerjakan & Selesai sesuai bukti GitHub | `◐` = Selesai Sebagian / Disesuaikan | `·` = Jeda / Tidak ada aktivitas | `✕` = Ditunda (*Out of Scope* MVP) | `▶` = Sedang / Menunggu pasca-responsi

| Kode | Work Package | Status | M1 | M2 | M3 | M4 | M5 | M6 | M7 | M8 | M9 | M10 | M11 | M12 | Bukti GitHub / Repo |
|---|---|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|---|
| **1.1.1–1.1.3** | Manajemen proyek, PRD & kontrol perubahan | Selesai | █ | █ | · | · | · | · | █ | · | █ | █ | █ | █ | `9841960`, PR `#1`–`#13`, Docs 8 & 10 |
| **1.2.1–1.2.3** | Identifikasi kebutuhan, PRD & use case | Selesai | █ | · | · | · | · | · | · | · | · | · | · | · | `5bcc054` (`PRD_QR_Order_v2.md`) |
| **1.3.1** | Desain arsitektur & alur sistem | Selesai | █ | · | · | · | · | · | · | · | · | · | · | · | `9619685` (`ALUR_SISTEM.md` + 9 PNG) |
| **1.3.2** | Desain basis data (Flyway `V1`–`V14`, 17 tabel) | Selesai | █ | █ | · | · | · | · | · | · | · | █ | · | █ | `6086f13`, `147d7fc`, `1742a51`, `36b5e90`, `15c1b81`, `07259aa` |
| **1.3.3** | Desain UI/UX Web & Flutter | Selesai | · | █ | · | · | · | · | · | · | █ | · | · | · | `62a83d5`, `247eb4b` |
| **1.4.1** | Backend API (Spring Boot, RBAC, Security, Session Lock) | Selesai | █ | █ | · | · | · | · | · | · | · | █ | · | █ | `f9b0f6e`, `147d7fc`, `1742a51`, `36b5e90`, `15c1b81`, `07259aa` |
| **1.4.2** | Web pelanggan (React PWA) | Selesai | · | █ | · | · | · | · | · | · | · | · | · | · | `62a83d5`, `550e415` (`customer-web/`) |
| **1.4.3** | Klien pelanggan Flutter Web *(pengganti APK + App Links)* | Disesuaikan | · | · | · | · | · | · | · | · | █ | · | · | █ | `247eb4b`, `0503dd1`, `07259aa` (`mobile/`) |
| **1.4.4** | Dashboard Kasir (Tunai/EDC), Dapur (KDS) & Panel QR | ~85% *(minus CRUD menu)* | · | █ | · | · | · | · | · | · | · | █ | · | █ | `ecec711`, `5e6cc27`, `36b5e90`, `0503dd1` |
| **1.4.5** | Modul promo/voucher & notifikasi | Ditunda (`CR-03`) | · | · | · | · | · | · | · | · | · | · | · | ✕ | Masuk Fase 2–3 di `PRD_QR_Order_v2.md` |
| **1.4.6** | Integrasi pembayaran QRIS Midtrans & alur kasir nyata | ~80% *(mode lokal DISABLED)* | █ | · | · | · | · | · | · | · | · | █ | · | █ | `15c1b81`, `5a178f7` (`QrisGateway`), `0503dd1` |
| **1.4.7** | Generator QR unik per meja (`qr_key` + Web URL) | Selesai (Web) | · | · | · | · | · | · | · | · | █ | · | · | █ | `247eb4b`, `07259aa` (`V14`, `TableQrSheetScreen`) |
| **1.5.1–1.5.2** | Pengujian unit & integrasi (Java, Flutter, Playwright) | Selesai | · | █ | · | · | · | · | █ | · | · | █ | · | █ | `48f742c` + 79 tes Java, 9 tes Flutter, 5 E2E |
| **1.5.3** | Pengujian keamanan, drill 100 req & Audit F&B *(UAT mitra menyusul)* | ~80% | · | · | · | · | · | · | · | · | · | █ | █ | █ | `test-security.ps1`, `local_drill.py`, `Audit_Operasional_FnB.md` |
| **1.6.1** | Deployment lokal Wi-Fi 1-klik + skrip Cloudflare/Backup | ~70% *(lokal aktif)* | · | · | · | · | · | · | · | · | · | █ | █ | █ | `5a178f7` (`ops/`), `f14e760`, `7ae5647` (`start-qr-order.bat`) |
| **1.6.2 & 1.6.4** | Panduan, dokumentasi keamanan & materi responsi | Selesai | █ | · | · | · | · | · | · | · | · | █ | · | █ | `README.md`, `Keamanan_QR_Order.md`, `Responsi_QR_Order.pdf` |
| **1.6.3** | Berita Acara Serah Terima (BAST) dengan mitra | Menunggu UAT | · | · | · | · | · | · | · | · | · | · | · | ▶ | Dijadwalkan setelah UAT outlet mitra & perbaikan 3 temuan audit |

---

## 4. Milestone Plan Revisi (Untuk Acuan Responsi)

| ID | Milestone | Target Awal | Realisasi Aktual | Status | Bukti Utama di Repositori |
|---|---|---|---|---|---|
| **M1** | PRD, kebutuhan & alur sistem selesai | M2 | **M1 (10–15 Okt)** | Tercapai | `5bcc054`, `9619685` |
| **M2** | Baseline perencanaan & skema awal | M2 | **M1 (12 Okt)** | Tercapai | `6086f13`, Dokumen 8 & 10 |
| **M3** | Desain arsitektur, ERD (`V1`–`V11`), UI/UX | M4 | **M1–M2 (13–20 Okt)** | Tercapai | `e84b9e6`, `9619685`, `1742a51` |
| **M4** | Backend API, JWT, Redis & kasir endpoints | M4 | **M2 (15–21 Okt)** | Tercapai | `f9b0f6e`, `147d7fc`, `5e6cc27` |
| **M5** | Web pelanggan (React & Flutter Web) + QR meja unik | M6 | **M2 → disempurnakan M9 & M12** | Tercapai | `62a83d5`, `247eb4b`, `07259aa` |
| **M6** | *(Revisi)* Pelanggan akses langsung lewat QR Web *(APK App Links & voucher ditunda)* | M7 | **M9–M12 (6–29 Des)** | Disesuaikan (`CR-02`) | `247eb4b`, `07259aa` |
| **M7** | Code freeze fitur inti: KDS, Kasir, RBAC, Keamanan QRIS & Sesi Meja | M8 | **M10–M12 (15–29 Des)** | Tercapai *(tanpa promo)* | `36b5e90`, `15c1b81`, `0503dd1`, `07259aa` |
| **M8** | Sistem jalan 1-klik di LAN + dokumentasi & skrip ops siap produksi | M10 | **M12 (28 Des)** | Tercapai lokal | `7ae5647`, `ops/run-local.ps1`, `Keamanan_QR_Order.md` |
| **M9** | Pengujian unit/integrasi/E2E/keamanan & Audit Operasional F&B | M10 | **M7, M10, M12 (25 Nov – 29 Des)** | Tercapai *(non-UAT mitra)* | `48f742c`, `test-security.ps1`, `Audit_Operasional_FnB.md` |
| **M10** | Responsi Proyek *(BAST & UAT mitra menyusul pasca-audit)* | M10 | **M12 (30 Des 2026)** | Berjalan | `Responsi_QR_Order.pdf`, `Responsi_QR_Order.sql` |
