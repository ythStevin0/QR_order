# QR Order di jam ramai

**Audit operasional · 29 Desember 2026 · versi `7ae5647`**

**Keputusan sementara — uji terbatas di satu outlet dengan staf pendamping.** Nilai yang paling jelas ada pada pengiriman pesanan lunas ke dapur tanpa menyalin ulang rincian. Pada konfigurasi lokal, pelanggan tetap datang ke kasir untuk membayar. Janji bebas antre dalam [PRD](../PRD_QR_Order_v2.md#L29) belum terbukti.

Untuk outlet yang sudah memakai POS, pastikan satu transaksi cukup dicatat sekali. Jika kasir harus mengetik ulang semua item ke POS, ukur tambahan waktu itu sebelum memutuskan memakai QR Order. Untuk outlet dengan sedikit antrean, pertahankan pilihan pesan langsung kepada staf.

## Apa manfaatnya bagi tiap orang?

| Pengguna | Yang sudah bisa dilakukan | Hal yang menentukan apakah layak dipakai |
|---|---|---|
| Pelanggan | Pindai QR meja lewat kamera HP, lihat menu dan total, kirim pesanan, pantau progres. | Paham harus membayar di mana, bisa menemukan kembali pesanan dan punya alternatif saat HP atau jaringan bermasalah. |
| Kasir | Cocokkan kode pada kartu, catat tunai dan kembalian atau persetujuan EDC. | Menemukan tagihan yang tepat saat ada banyak pesanan mirip, tanpa salah melunasi atau memasukkan data dua kali. |
| Dapur dan pengantar | Antrean menampilkan pesanan lunas, jumlah, catatan dan tahap masak. | Bisa menghentikan penjualan menu habis dan membedakan makanan siap dengan makanan yang sudah diambil atau diantar. |
| Pemilik | Admin melihat pesanan terbaru dan dapat membuka kasir atau dapur. | Bisa mencocokkan uang per metode saat tutup kas, meninjau pesanan menggantung dan mengetahui waktu tunggu yang sebenarnya. |

Belum ada wawancara atau pengamatan langsung dari outlet pengguna. Studi [Rumah Seduh](https://jurnal.kharisma.ac.id/kharismatech/article/view/636) mendokumentasikan antrean dan kesalahan pencatatan. Studi [Goemerot](https://ojs.baliacademicpublishing.com/index.php/balijournalhtcr/article/view/119) menemukan sebagian pelanggan masih memerlukan bantuan staf. Keduanya memberi pertanyaan untuk uji lapangan. Besar manfaat di outlet ini masih harus diukur.

## Tiga temuan untuk diperbaiki lebih dulu

### 1. Pelanggan kehilangan akses ke pesanan setelah memuat ulang halaman

Di Flutter Web, buat pesanan Meja 05, pilih tunai, tutup pesan berisi kode, lalu muat ulang tab. Sebelum dimuat ulang, layar menampilkan `PENDING_PAYMENT`. Sesudahnya, penanda pesanan dan kode tidak terlihat. Selama empat detik setelah menu kembali tampil tidak ada permintaan status untuk pesanan tersebut. Kasir masih dapat menemukan pesanan yang sama. Pelanggan berisiko memesan ulang.

| Sebelum | Sesudah |
|---|---|
| <img src="bukti-fnb/sebelum-muat-ulang.png" width="230" alt="Meja 05 dengan penanda pesanan aktif"> | <img src="bukti-fnb/sesudah-muat-ulang.png" width="230" alt="Meja 05 kembali ke menu tanpa penanda pesanan"> |

**Perbaikan yang diusulkan.** Tampilkan “Menunggu pembayaran di kasir” beserta kode dan total. Pulihkan pesanan yang masih aktif di tab yang sama setelah memeriksa hak akses dan status ke server. Jangan mengandalkan nomor meja saja. Pada perangkat lain atau sesi baru, pesanan sebelumnya harus tetap privat.

**Uji lulus bila** memuat ulang sebelum dan sesudah pembayaran menampilkan status pesanan yang sama, tanpa membuat pesanan kedua. Uji juga pindah meja dan sesi baru. [Token Flutter](../mobile/lib/features/customer/services/customer_api_service.dart#L43) dan [status aktif](../mobile/lib/features/customer/providers/customer_provider.dart#L411) berada di memori. [Klien React](../customer-web/src/App.tsx#L118) memiliki mekanisme pemulihan tersendiri.

### 2. Kasir harus menggulir saat banyak pesanan masuk

Setelah 20 pesanan baru diterima, pesanan Meja 05 tidak ada pada 20 entri pertama. Layar tidak menyediakan kolom pencarian. Pesanan ditemukan setelah membuka **Pesanan sebelumnya**. Lihat [layar kasir saat ramai](bukti-fnb/kasir-saat-ramai.png), [ukuran halaman](../mobile/lib/features/auth/screens/staff_dashboard.dart#L23) dan [parameter daftar](../backend/src/main/java/com/qrorder/ordering/api/OrderController.java#L50).

**Perbaikan yang diusulkan.** Utamakan tagihan belum lunas dan sediakan pencarian kode delapan karakter atau nomor meja di seluruh antrean outlet. Cocokkan rincian dan total sebelum konfirmasi. Jika ada beberapa kecocokan, minta kasir memilih.

**Uji lulus bila** staf menemukan pesanan paling lama di antara 30 tagihan, termasuk dua tagihan dengan meja dan nominal sama, tanpa membuka halaman berikutnya. Usulan target awal maksimal 10 detik, tanpa salah lunas.

### 3. Pesanan pelanggan berbeda dapat berbagi batas permintaan

Setelah jeda 61 detik, uji mengirim 21 pesanan berbeda secara berurutan melalui satu proksi ke database sementara. Sebanyak 20 menerima HTTP 201 dan satu menerima HTTP 429. [Aturan backend](../backend/src/main/java/com/qrorder/shared/ratelimit/ApiLimits.java#L31) menghitung berdasarkan alamat yang dilihat server, metode dan rute. [Proksi lokal](../e2e/script-serve-flutter.mjs) menghubungkan permintaan ke backend melalui laptop.

**Dampak.** Ini membuktikan batas pada jalur uji. Kapasitas per outlet bergantung pada jaringan dan konfigurasi saat digunakan. Uji beberapa HP pada Wi-Fi dan jalur proksi tujuan sebelum jam ramai. Pertahankan pembatasan, bedakan sesi pelanggan secara aman, dan tampilkan waktu tunggu tanpa menghilangkan keranjang. Percobaan ulang harus menghasilkan satu pesanan.

## Kontrol yang dibutuhkan saat operasional

- **Pesanan tertunda.** Dari 23 pesanan lokal, dua masih menunggu pembayaran. Satu berusia lebih dari 24 jam tanpa catatan pembayaran. Riwayat pengembangan dapat berisi latihan. [Rekonsiliasi yang ditemukan](../backend/src/main/java/com/qrorder/payment/infrastructure/PaymentRepository.java#L17) memeriksa referensi QR. Sediakan peninjauan tagihan lama, pembatalan beralasan oleh staf berwenang, dan alur terpisah untuk transaksi yang sudah lunas. Pertahankan riwayat.
- **Menu habis.** [Server menolak item habis](../backend/src/main/java/com/qrorder/ordering/application/OrderServiceImpl.java#L145). [API katalog](../backend/src/main/java/com/qrorder/catalog/api/CatalogController.java) saat ini hanya menyediakan operasi baca, walaupun [PRD](../PRD_QR_Order_v2.md#L211) menandai pengaturan menu sebagai tersedia. Uji staf menonaktifkan satu menu, pelanggan baru tidak bisa memesannya, dan pelanggan yang sudah membuka keranjang tetap bisa membeli item lain.
- **Waktu dapur.** [Urutan antrean](../backend/src/main/java/com/qrorder/ordering/infrastructure/OrderRepository.java#L28) dan [jam pada kartu](../mobile/lib/features/kitchen/widgets/order_card.dart#L180) memakai waktu pembuatan. [Metrik dapur](../backend/src/main/java/com/qrorder/kitchen/application/KitchenServiceImpl.java#L74) menghitung sejak lunas. Uji pesanan A dibuat lebih dulu tetapi dibayar setelah B. Sepakati apakah prioritas mengikuti pembayaran. Bedakan “menunggu bayar” dari “menunggu masak”. Gunakan “Sudah diambil” untuk take away.
- **Tutup kas.** [Dashboard admin](../mobile/lib/features/auth/screens/staff_dashboard.dart#L145) menampilkan daftar transaksi. Pemilik masih perlu membandingkan tunai, persetujuan EDC, dan pengecualian dengan bukti fisik. Periksa pula siapa yang berwenang mengubah status dan membatalkan pesanan.

### Laporan yang bisa dijalankan sekarang

[Kueri PostgreSQL baca-saja](Audit_Operasional_FnB.sql) telah diuji dengan transaksi `READ ONLY`. Jalankan dari akar proyek di PowerShell untuk outlet 1, zona waktu Jakarta.

```powershell
Get-Content .\docs\Audit_Operasional_FnB.sql -Raw -Encoding UTF8 |
  podman exec -i qrorder-local-5433 psql -X -h 127.0.0.1 -p 5433 -U qrorder -d qrorder -v ON_ERROR_STOP=1
```

Hasil pertama merangkum pembayaran bruto per hari dan metode. Hasil kedua mengukur median waktu pesan sampai lunas dan waktu lunas sampai siap untuk 90% sampel yang lengkap, berdasarkan hari pesanan dibuat. Keduanya mencakup hari ini dan enam hari sebelumnya. Hasil ketiga menunjukkan semua tagihan tertunda. Periksa jumlah sampel, pergantian hari, transaksi latihan, dan kemungkinan transaksi ganda sebelum menarik kesimpulan. Laporan ini belum mencakup rekonsiliasi akhir per sif atau pengembalian dana.

## Uji lapangan untuk memutuskan lanjut atau tunda

Usulan awal untuk satu outlet. Amati dua periode ramai dengan cara lama dan dua periode sebanding dengan QR pada beberapa meja. Samakan jumlah staf dan pisahkan makan di tempat dari take away. Sediakan jalur pesan dengan bantuan staf. Catat pelanggan yang memilih jalur tersebut dan alasannya. Hindari menghitung hanya pesanan yang berhasil.

| Siapa | Pertanyaan saat observasi | Ukuran yang dicatat |
|---|---|---|
| Pelanggan | “Setelah menekan pesan, apa yang Anda tunggu? Coba tunjukkan pesanan Anda lagi.” | Waktu sampai pesanan diterima, jumlah yang meminta bantuan atau mengulang pesanan, penyebab berhenti. |
| Kasir | “Tunjukkan tagihan lama saat dua orang dari meja yang sama datang.” | Detik pencarian, jumlah input ulang ke POS, salah tagihan dan koreksi. |
| Dapur dan pengantar | “Apa yang Anda lakukan saat satu menu habis atau dua pesanan siap bersama?” | Pesanan yang harus diubah, waktu lunas sampai siap dan siap sampai diserahkan. |
| Pemilik | “Bagaimana Anda membuktikan kas dan EDC hari ini cocok? Apa yang harus ditelusuri manual?” | Menit menutup kas, jumlah selisih dan tagihan menggantung. |

**Lanjutkan** jika waktu layanan atau kerja ulang membaik dan beban tidak berpindah ke kasir atau dapur. **Hentikan perluasan** jika ada salah lunas, pesanan hilang, atau uang tidak bisa dicocokkan. Jika hambatan utama adalah pembayaran, uji jalur pembayaran mandiri yang sudah terverifikasi atau integrasi POS sebelum menambah fitur lain. Hasil beberapa sif hanya memberi arah awal.

## Peran tiga alat yang diminta

**[Agency Agents](https://github.com/msitarzewski/agency-agents).** Gunakan [Feedback Synthesizer](https://github.com/msitarzewski/agency-agents/blob/main/product/product-feedback-synthesizer.md) untuk mengelompokkan kejadian per peran, [Evidence Collector](https://github.com/msitarzewski/agency-agents/blob/main/testing/testing-evidence-collector.md) untuk mengumpulkan bukti, dan [Reality Checker](https://github.com/msitarzewski/agency-agents/blob/main/testing/testing-reality-checker.md) untuk menentukan uji kelulusan. Laporan ini memakai panduannya tanpa menjalankan agen tambahan.

**[PostHog](https://github.com/PostHog/posthog).** Gunakan data operasional di atas dahulu. Jika belum jelas di mana pelanggan berhenti, uji [funnel](https://posthog.com/docs/product-analytics/funnels) dengan [event eksplisit](https://posthog.com/docs/product-analytics/capture-events) di lingkungan uji.

- Di browser, ukur `qr_opened`, `menu_loaded`, `checkout_started`, `order_accepted` dan `order_recovered`. Catat kegagalan terpisah dengan kategori galat. Hitung per sesi pemesanan, bedakan pemuatan ulang dari pesanan baru.
- Di server, hitung perubahan `PAID`, `READY`, dan `COMPLETED` satu kali per perpindahan sah. Hubungkan waktu di database sendiri. Sesi kasir dan pelanggan berbeda sehingga funnel satu pengguna lintas dua layar bisa menyesatkan.
- Batasi atribut pada jenis layanan, versi aplikasi, tahap dan kategori galat. Hindari nama, catatan bebas, kode pesanan, URL lengkap, token dan rincian pembayaran. Biarkan perekaman sesi dan penangkapan otomatis nonaktif. Evaluasi [kontrol privasi](https://posthog.com/docs/session-replay/privacy) sebelum penggunaan lebih lanjut. Tidak ada SDK, pelacakan, atau pengiriman data proyek ke PostHog dalam audit ini.

**[Modern Web Guidance](https://github.com/GoogleChrome/modern-web-guidance).** Pemindaian `npx modern-web-guidance@1.0.5 legacy-scan . --json` mendapati 0 temuan pada 19 file yang memenuhi syarat, 52 aturan dan 38 panduan. Pemindaian khusus `customer-web/src mobile/web` mencakup 16 file yang tumpang tindih dengan pemindaian pertama. Pemindai ini tidak menilai seluruh perilaku Flutter/Dart.

- Chrome ukuran 390 × 844 membuka Meja 05 melalui alamat Wi-Fi. Di HTTP LAN, `isSecureContext` bernilai false, `getUserMedia` dan `BarcodeDetector` tidak tersedia dalam pengujian. [Pemindai internal](../mobile/web/index.html#L99) beralih ke foto, sedangkan [proksi tamu](../e2e/script-serve-flutter.mjs#L67) membatasi bantuan dekode ke laptop. Utamakan kamera bawaan HP yang langsung membuka tautan. Untuk [kamera dalam browser](https://developer.mozilla.org/en-US/docs/Web/API/MediaDevices/getUserMedia), uji HTTPS, penolakan izin dan perangkat fisik.
- [Formulir kustomisasi React](../customer-web/src/components/ItemCustomizeModal.tsx) tetap terbuka saat Esc ditekan. Fokus masih pada tombol Tambah di belakangnya, dan browser tidak menemukan peran dialog. Ikuti panduan `platform-controls-dismiss-dialog` dan uji [dialog native](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/dialog), fokus awal, Esc, serta pengembalian fokus. Kedua HTML sumber membatasi zoom, tetapi Flutter mengubah viewport menjadi maksimum 5× saat berjalan. Periksa zoom pada HP fisik.

## Batas bukti dan cara mengulang

Enam [skenario Playwright proyek](../e2e/tests/qr-order-flow.spec.ts) lulus di Chrome dengan PostgreSQL dan Redis sementara. Cakupannya meliputi QR valid dan tidak valid, pemulihan setelah katalog bermasalah, take away pada React, makan di tempat tunai dan EDC pada Flutter, serta akses admin. Hasil EDC membuktikan pencatatan persetujuan uji. Tidak ada transaksi bank, pembayaran QRIS nyata, atau uji pada HP fisik.

Percobaan pertama pada port 13001 dihentikan karena [Flutter mengarah ke port 8080 untuk port HTTP lain](../mobile/lib/core/constants/api_constants.dart#L22). Pemeriksaan saat itu menemukan 23 pesanan lokal dan nol perubahan pesanan selama percobaan. Pengujian ulang memakai salinan sementara dengan Flutter di 5173, React di 15173, API uji di 18089 dan pemeriksaan tujuan API sebelum tiap skenario. Layanan lokal di 3001 dan 8080 tetap berjalan.

Skenario ketujuh merupakan pengamatan tambahan sementara. Ulangi hanya pada database terpisah. Mulai dengan satu pesanan belum lunas, muat ulang tab, tunggu 61 detik, kirim 21 pesanan berbeda dari satu alamat IP dalam satu menit lalu cari pesanan pertama di kasir. Uji ini berhasil mereproduksi masalah. Pemeriksaan akhir menemukan layanan lokal sehat, 23 pesanan tetap tercatat, nol pesanan dari antrean uji di database lokal dan seluruh port uji telah ditutup. Belum ada perubahan pada aplikasi.
