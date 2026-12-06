import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/onboarding_screen.dart';
import 'features/auth/screens/sign_in_screen.dart';
import 'features/auth/screens/splash_screen.dart';
import 'features/customer/screens/main_shell_screen.dart';
import 'features/customer/screens/scan_qr_screen.dart';
import 'features/customer/screens/table_qr_sheet_screen.dart';
import 'features/kitchen/screens/kitchen_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
  final screenParam = Uri.base.queryParameters['screen'];
  runApp(
    ProviderScope(
      child: QrOrderKitchenApp(initialScreen: screenParam),
    ),
  );
}

class QrOrderKitchenApp extends ConsumerWidget {
  final String? initialScreen;

  const QrOrderKitchenApp({super.key, this.initialScreen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final authNotifier = ref.read(authProvider.notifier);

    Widget home;
    if (initialScreen == 'kds' && auth.stage == AppFlowStage.splash) {
      home = KitchenScreen(
        onBackToCustomerApp: authNotifier.openCustomerApp,
        onOpenQrSheet: authNotifier.openQrTableSheet,
      );
    } else {
      switch (auth.stage) {
        case AppFlowStage.splash:
          home = const SplashScreen();
        case AppFlowStage.onboarding:
          home = const OnboardingScreen();
        case AppFlowStage.signIn:
          home = const SignInScreen();
        case AppFlowStage.scanQr:
          home = const ScanQrScreen();
        case AppFlowStage.customerHome:
          home = const MainShellScreen();
        case AppFlowStage.kitchenKds:
          home = KitchenScreen(
            onBackToCustomerApp: authNotifier.openCustomerApp,
            onOpenQrSheet: authNotifier.openQrTableSheet,
          );
        case AppFlowStage.qrTableSheet:
          home = const TableQrSheetScreen();
      }
    }

    return MaterialApp(
      title: 'QR Order',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: auth.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: home,
    );
  }
}
