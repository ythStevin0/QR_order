import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/qr_code_matrix.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/network/api_client.dart';

final _tableCodes = FutureProvider.autoDispose.family<Map<String, String>, int>((ref, outlet) async {
  final res = await ApiClient().dio.get('/outlets/$outlet/table-codes');
  return {for (final item in res.data['data'] as List) item['tableNumber'] as String: item['code'] as String};
});

class TableQrSheetScreen extends ConsumerStatefulWidget {
  const TableQrSheetScreen({super.key});

  @override
  ConsumerState<TableQrSheetScreen> createState() => _TableQrSheetScreenState();
}

class _TableQrSheetScreenState extends ConsumerState<TableQrSheetScreen> {
  late final TextEditingController _originController;
  String _baseOrigin = kIsWeb ? Uri.base.origin : '';

  @override
  void initState() {
    super.initState();
    _originController = TextEditingController(text: _baseOrigin);
    _detectLanOrigin();
  }

  Future<void> _detectLanOrigin() async {
    if (!kIsWeb) return;
    // When opened on PC via localhost:3001, ask the local Node server for LAN IP
    if (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1') {
      try {
        final res = await Dio().get('${Uri.base.origin}/__lan_info');
        final data = res.data;
        if (data is Map && data['lanOrigin'] != null && mounted) {
          final detected = data['lanOrigin'].toString().trim();
          if (detected.isNotEmpty) {
            setState(() {
              _baseOrigin = detected;
              _originController.text = detected;
            });
          }
        }
      } catch (_) {
        // Keep the current origin if LAN discovery is unavailable.
      }
    }
  }

  @override
  void dispose() {
    _originController.dispose();
    super.dispose();
  }

  Future<void> _copyLink(String url, String title) async {
    try {
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Link $title disalin')));
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gagal menyalin. Pilih alamat di bawah QR.')));
    }
  }

  void _showLargeQrModal({
    required String title,
    required String subtitle,
    required String url,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.grey.shade300, width: 1.5),
                  ),
                  child: RealQrCodeWidget(
                    data: url,
                    size: 240,
                  ),
                ),
                const SizedBox(height: 12),
                SelectableText(
                  url,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Tutup'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _copyLink(url, title),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(44),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 17),
                        label: const Text(
                          'Salin Link',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final outletId = ref.watch(authProvider).grant!.outletId;
    final codes = ref.watch(_tableCodes(outletId));
    final authNotifier = ref.read(authProvider.notifier);

    final tables = codes.value ?? const <String, String>{};

    final takeawayUrl = QrPayloadParser.buildQrUrl(
      baseOrigin: _baseOrigin,
      outletId: outletId,
      orderType: 'TAKE_AWAY',
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F4),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Kembali',
          onPressed: authNotifier.openStaffHome,
        ),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Panel Kode QR Meja & Take Away',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              'Arahkan kamera HP Anda ke salah satu QR di bawah untuk langsung memesan sesuai meja',
              style: TextStyle(fontSize: 11.5, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => authNotifier.openKds(),
            icon: const Icon(
              Icons.soup_kitchen_rounded,
              color: AppTheme.primaryOrange,
              size: 18,
            ),
            label: const Text(
              'Buka KDS',
              style: TextStyle(
                color: AppTheme.primaryOrange,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // LAN Origin configuration banner so phone camera resolves PC IP
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.wifi_rounded,
                      color: AppTheme.primaryOrange,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Alamat Wi-Fi Server (Pastikan HP & Laptop di Wi-Fi yang Sama)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _originController,
                        onSubmitted: (val) {
                          if (val.trim().isNotEmpty) {
                            setState(() => _baseOrigin = val.trim());
                          }
                        },
                        decoration: InputDecoration(
                          labelText: 'URL Aplikasi untuk Isi QR',
                          hintText: 'https://pesan.example.com',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: () {
                          final next = _originController.text.trim();
                          if (next.isNotEmpty) {
                            setState(() => _baseOrigin = next);
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Terapkan URL',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (codes.isLoading)
            const Center(child: CircularProgressIndicator())
          else if (codes.hasError)
            Column(children: [
              const Text('QR tidak dapat dimuat. Pastikan Anda masuk sebagai kasir atau admin di laptop.'),
              TextButton(onPressed: () => ref.invalidate(_tableCodes(outletId)), child: const Text('Coba lagi')),
            ])
          else if (_baseOrigin.isEmpty)
            const Text('Masukkan alamat aplikasi sebelum membuat QR.')
          else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth > 1050
                  ? 4
                  : constraints.maxWidth > 720
                      ? 3
                      : constraints.maxWidth > 460
                          ? 2
                          : 1;

              final allCards = <(String, String, String, bool)>[
                (
                  'QR Take Away',
                  'Konter Bawa Pulang',
                  takeawayUrl,
                  true,
                ),
                ...tables.keys.map(
                  (t) => (
                    'Meja $t',
                    'Outlet #$outletId • Dine-In',
                    QrPayloadParser.buildQrUrl(
                      baseOrigin: _baseOrigin,
                      outletId: outletId,
                      tableCode: tables[t],
                      orderType: 'DINE_IN',
                      tableNumber: t,
                    ),
                    false,
                  ),
                ),
              ];

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: allCards.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  mainAxisExtent: 315,
                ),
                itemBuilder: (context, index) {
                  final (title, subtitle, url, isTakeaway) = allCards[index];
                  return InkWell(
                    onTap: () => _showLargeQrModal(
                      title: title,
                      subtitle: subtitle,
                      url: url,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isTakeaway
                              ? AppTheme.primaryOrange
                              : Colors.grey.shade200,
                          width: isTakeaway ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isTakeaway
                                  ? AppTheme.primaryOrange
                                  : AppTheme.primaryOrangeLight,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: isTakeaway
                                    ? Colors.white
                                    : AppTheme.primaryOrange,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          RealQrCodeWidget(
                            data: url,
                            size: 168,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontFamily: 'monospace',
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              TextButton.icon(
                                onPressed: () => _copyLink(url, title),
                                icon: const Icon(Icons.copy_rounded, size: 14),
                                label: const Text(
                                  'Salin Link',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
