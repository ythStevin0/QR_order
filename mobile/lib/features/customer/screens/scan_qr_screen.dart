import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/qr_code_matrix.dart';
import '../../../core/utils/web_qr_scanner.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/customer_provider.dart';

class ScanQrScreen extends ConsumerStatefulWidget {
  const ScanQrScreen({super.key});

  @override
  ConsumerState<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends ConsumerState<ScanQrScreen> {
  final TextEditingController _manualController = TextEditingController();
  bool _isProcessing = false;
  String? _scannerMessage;

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  Future<void> _processScannedValue(String rawValue) async {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _scannerMessage = null;
    });

    final ok =
        await ref.read(customerProvider.notifier).applyScannedQr(trimmed);

    if (!mounted) return;
    setState(() => _isProcessing = false);

    if (ok) {
      ref.read(authProvider.notifier).enterCustomerHomeAfterScan();
    }
  }

  Future<void> _handleLiveScan() async {
    setState(() => _scannerMessage = null);
    final res = await WebQrScanner.scanLiveCamera();
    if (!mounted || res.cancelled) return;
    if (res.error != null) {
      setState(() => _scannerMessage = res.error);
      return;
    }
    if (res.code != null) {
      await _processScannedValue(res.code!);
    }
  }

  Future<void> _handlePhotoScan() async {
    setState(() => _scannerMessage = null);
    final res = await WebQrScanner.scanFromPhotoCapture();
    if (!mounted || res.cancelled) return;
    if (res.error != null) {
      setState(() => _scannerMessage = res.error);
      return;
    }
    if (res.code != null) {
      await _processScannedValue(res.code!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(customerProvider);
    final authNotifier = ref.read(authProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final softFill = isDark ? AppTheme.surfaceDark : AppTheme.inputFillLight;

    final tables = state.availableTables.isNotEmpty
        ? state.availableTables
        : List.generate(20, (i) => (i + 1).toString().padLeft(2, '0'));
    final errorBanner = _scannerMessage ?? state.contextError;

    return MobileViewportFrame(
      child: Scaffold(
        backgroundColor: isDark ? AppTheme.darkBg : Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              // Top bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => authNotifier.openSignIn(),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: softFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 16,
                        ),
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        'Scan QR Meja',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => authNotifier.openQrTableSheet(),
                      borderRadius: BorderRadius.circular(12),
                      child: Tooltip(
                        message: 'Lihat Kode QR Semua Meja',
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryOrangeLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.qr_code_2_rounded,
                            size: 20,
                            color: AppTheme.primaryOrange,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                    // Scanner Hero Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFFF6D1A), AppTheme.primaryOrange],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color:
                                AppTheme.primaryOrange.withValues(alpha: 0.25),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 112,
                            height: 112,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(
                                color: Colors.white,
                                width: 2.5,
                              ),
                            ),
                            child: Center(
                              child: _isProcessing
                                  ? const CircularProgressIndicator(
                                      color: Colors.white,
                                    )
                                  : const Icon(
                                      Icons.qr_code_scanner_rounded,
                                      size: 58,
                                      color: Colors.white,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Pindai Barcode / QR Meja Anda',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Arahkan kamera HP ke QR yang tertera di meja (atau QR Take Away di kasir) agar pesanan langsung terhubung ke meja Anda.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton.icon(
                              onPressed: _isProcessing ? null : _handleLiveScan,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppTheme.primaryOrange,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.camera_alt_rounded),
                              label: const Text(
                                'Buka Kamera & Scan QR',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 40,
                            child: OutlinedButton.icon(
                              onPressed:
                                  _isProcessing ? null : _handlePhotoScan,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.7),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                Icons.photo_camera_back_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Ambil Foto / Galeri QR',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (errorBanner != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: Colors.red.shade700,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                errorBanner,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red.shade800,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Text(
                      'Masukkan Kode / URL QR Manual',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _manualController,
                            onSubmitted: _processScannedValue,
                            decoration: InputDecoration(
                              hintText: 'Contoh: 05 atau MEJA:1:05',
                              prefixIcon: const Icon(
                                Icons.qr_code_rounded,
                                size: 20,
                              ),
                              filled: true,
                              fillColor: softFill,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 13,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          height: 46,
                          child: ElevatedButton(
                            onPressed: _isProcessing
                                ? null
                                : () => _processScannedValue(
                                      _manualController.text,
                                    ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.darkCharcoal,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              'Buka Meja',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Simulasi Scan QR Sesuai Meja',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => authNotifier.openQrTableSheet(),
                          icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                          label: const Text(
                            'Tampilkan QR',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Ketuk salah satu meja aktif di bawah untuk mensimulasikan hasil scan QR meja tersebut:',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Take Away QR option
                    InkWell(
                      onTap: _isProcessing
                          ? null
                          : () => _processScannedValue(
                                QrPayloadParser.buildQrUrl(
                                  baseOrigin: ApiConstants.defaultWebOrigin,
                                  outletId: state.outletId,
                                  orderType: 'TAKE_AWAY',
                                ),
                              ),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryOrangeLight,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color:
                                AppTheme.primaryOrange.withValues(alpha: 0.4),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.shopping_bag_rounded,
                              color: AppTheme.primaryOrange,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'QR Take Away (Bawa Pulang)',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    'Scan QR Konter Kasir • Nomor antrean otomatis',
                                    style: TextStyle(fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 15,
                              color: AppTheme.primaryOrange,
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Dynamic active tables grid from backend
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: tables.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.55,
                      ),
                      itemBuilder: (context, index) {
                        final tableNo = tables[index];
                        final qrUrl = QrPayloadParser.buildQrUrl(
                          baseOrigin: ApiConstants.defaultWebOrigin,
                          outletId: state.outletId,
                          orderType: 'DINE_IN',
                          tableNumber: tableNo,
                        );
                        return Semantics(
                          button: true,
                          label: 'Simulasi QR Meja $tableNo',
                          child: InkWell(
                            onTap: _isProcessing
                                ? null
                                : () => _processScannedValue(qrUrl),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              decoration: BoxDecoration(
                                color: softFill,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.qr_code_rounded,
                                    size: 16,
                                    color: AppTheme.primaryOrange,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Meja $tableNo',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
