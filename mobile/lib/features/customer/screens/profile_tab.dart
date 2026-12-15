import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/customer_provider.dart';
import '../widgets/qris_payment_sheet.dart';

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  void _showApiSettingsDialog(BuildContext context, WidgetRef ref) {
    final controller =
        TextEditingController(text: ApiClient().dio.options.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pengaturan URL Server API'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Base URL Backend',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final next = controller.text.trim();
              final changed = await ApiClient().updateBaseUrl(next);
              if (!ctx.mounted) return;
              if (!changed) {
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('URL tidak valid atau sesi staf masih aktif.')));
                return;
              }
              ref.read(customerProvider.notifier).loadCatalog();
              Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final authNotifier = ref.read(authProvider.notifier);
    final customerState = ref.watch(customerProvider);
    final customerNotifier = ref.read(customerProvider.notifier);
    final isDark = authState.isDarkMode;
    final fillColor = isDark ? AppTheme.surfaceDark : AppTheme.inputFillLight;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // Top Header matching "Profile" in photo
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: () => customerNotifier.setTab(0),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
              ),
            ),
            const Text(
              'Profil',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            InkWell(
              onTap: () => authState.session.isAuthenticated
                  ? authNotifier.logout()
                  : authNotifier.openSignIn(),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  authState.session.isAuthenticated
                      ? Icons.logout_rounded
                      : Icons.login_rounded,
                  size: 19,
                  color: AppTheme.primaryOrange,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // User Profile Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppTheme.primaryOrangeLight,
                child: const Icon(
                  Icons.person_rounded,
                  size: 28,
                  color: AppTheme.primaryOrange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      authState.session.displayName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      authState.session.primaryRoleLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => authNotifier.openSignIn(),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Highlighted Outlet & Order Status Card (matching golden balance card in photo)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8E7),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 17,
                backgroundColor: Color(0xFFF59E0B),
                child: Icon(Icons.storefront_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customerState.outletContext?.outletName ?? 'Outlet Utama',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.darkCharcoal,
                      ),
                    ),
                    Text(
                      customerState.contextLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                customerState.activeOrder != null
                    ? formatRupiah(customerState.activeOrder!.total)
                    : 'Aktif',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.darkCharcoal,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Dark Mode Toggle matching photo
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppTheme.darkCharcoal,
                child: Icon(Icons.dark_mode_rounded,
                    color: Colors.white, size: 17),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Mode Gelap',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              Switch(
                value: isDark,
                activeThumbColor: AppTheme.primaryOrange,
                onChanged: (_) => authNotifier.toggleDarkMode(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Colorful menu list matching photo
        _ProfileMenuRow(
          icon: Icons.qr_code_scanner_rounded,
          iconBg: const Color(0xFF7C3AED),
          title: 'Scan Ulang QR Meja',
          subtitle: customerState.contextLabel,
          onTap: () => authNotifier.openScanQr(),
        ),
        _ProfileMenuRow(
          icon: Icons.qr_code_2_rounded,
          iconBg: const Color(0xFFEA580C),
          title: 'Daftar Kode QR Semua Meja',
          subtitle: 'Tampilkan QR Meja 01–20 untuk dipindai lewat HP',
          onTap: () => authNotifier.openQrTableSheet(),
        ),
        _ProfileMenuRow(
          icon: Icons.soup_kitchen_rounded,
          iconBg: AppTheme.primaryOrange,
          title: 'Layar Dapur / KDS (Mode Staf)',
          subtitle: 'Pantau & proses antrean pesanan masuk',
          onTap: () => authNotifier.openKds(),
        ),
        _ProfileMenuRow(
          icon: Icons.receipt_long_rounded,
          iconBg: const Color(0xFF16A34A),
          title: 'Status Pesanan Aktif',
          subtitle: customerState.activeOrder != null
              ? 'Status saat ini: ${customerState.activeOrder!.status}'
              : 'Belum ada pesanan aktif',
          onTap: () {
            if (customerState.activeOrder == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Belum ada pesanan aktif saat ini.')),
              );
              return;
            }
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => const OrderStatusTrackerSheet(),
            );
          },
        ),
        _ProfileMenuRow(
          icon: Icons.favorite_rounded,
          iconBg: Colors.redAccent,
          title: 'Menu Favorit Saya',
          subtitle: '${customerState.favoriteIds.length} menu ditandai favorit',
          onTap: () => customerNotifier.setTab(1),
        ),
        _ProfileMenuRow(
          icon: Icons.settings_ethernet_rounded,
          iconBg: const Color(0xFF2563EB),
          title: 'Pengaturan Server API',
          subtitle: ApiClient().dio.options.baseUrl,
          onTap: () => _showApiSettingsDialog(context, ref),
        ),
        _ProfileMenuRow(
          icon: Icons.slideshow_rounded,
          iconBg: const Color(0xFF0D9488),
          title: 'Lihat Ulang Onboarding',
          subtitle: 'Tampilkan panduan pemesanan QR Order',
          onTap: () => authNotifier.replayOnboarding(),
        ),
      ],
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ProfileMenuRow({
    required this.icon,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: iconBg,
                child: Icon(icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }
}
