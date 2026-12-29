import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/network/api_client.dart';
import 'features/auth/screens/staff_dashboard.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/onboarding_screen.dart';
import 'features/auth/screens/sign_in_screen.dart';
import 'features/auth/screens/splash_screen.dart';
import 'features/customer/screens/main_shell_screen.dart';
import 'features/customer/screens/scan_qr_screen.dart';
import 'features/customer/services/visit_storage_stub.dart'
    if (dart.library.js_interop) 'features/customer/services/visit_storage_web.dart';
import 'features/customer/screens/table_qr_sheet_screen.dart';
import 'features/kitchen/screens/kitchen_screen.dart';

Future<void> main() async {
  preserveQrFragment();
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
  try {
    await ApiClient().restoreBaseUrl();
  } catch (_) {
    // Keep the configured API endpoint if preferences are unavailable.
  }
  runApp(const ProviderScope(child: QrOrderKitchenApp()));
}

class QrOrderKitchenApp extends ConsumerWidget {
  const QrOrderKitchenApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final home = switch (auth.stage) {
      AppFlowStage.restoring => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      AppFlowStage.splash => const SplashScreen(),
      AppFlowStage.onboarding => const OnboardingScreen(),
      AppFlowStage.signIn => const SignInScreen(),
      AppFlowStage.scanQr => const ScanQrScreen(),
      AppFlowStage.customerHome => const MainShellScreen(),
      AppFlowStage.qrTableSheet => const TableQrSheetScreen(),
      AppFlowStage.admin || AppFlowStage.cashier => StaffDashboard(
        key: ValueKey((auth.stage, auth.grant)),
      ),
      AppFlowStage.kitchenKds => const KitchenScreen(),
    };

    return MaterialApp(
      key: ValueKey(auth.session.isAuthenticated),
      title: 'QR Order',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: auth.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: home,
    );
  }
}
