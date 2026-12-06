import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/qr_code_matrix.dart';
import '../../customer/providers/customer_provider.dart';
import '../models/auth_session.dart';

enum AppFlowStage {
  splash,
  onboarding,
  signIn,
  scanQr,
  customerHome,
  kitchenKds,
  qrTableSheet,
}

class AppAuthState {
  final AppFlowStage stage;
  final AuthSession session;
  final bool isDarkMode;
  final bool isLoading;
  final String? errorMessage;

  const AppAuthState({
    this.stage = AppFlowStage.splash,
    this.session = const AuthSession(),
    this.isDarkMode = false,
    this.isLoading = false,
    this.errorMessage,
  });

  AppAuthState copyWith({
    AppFlowStage? stage,
    AuthSession? session,
    bool? isDarkMode,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppAuthState(
      stage: stage ?? this.stage,
      session: session ?? this.session,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthNotifier extends Notifier<AppAuthState> {
  @override
  AppAuthState build() {
    final screenParam = Uri.base.queryParameters['screen']?.toLowerCase();
    if (screenParam == 'kds') {
      return AppAuthState(
        stage: AppFlowStage.kitchenKds,
        session: AuthSession.guest(),
      );
    }
    if (screenParam == 'qr' || screenParam == 'qr-codes') {
      return AppAuthState(
        stage: AppFlowStage.qrTableSheet,
        session: AuthSession.guest(),
      );
    }

    // Direct QR scan entry (e.g. phone scanned http://<IP>:3001/?outlet=1&table=05)
    final qrFromUrl = QrPayloadParser.fromUri(Uri.base);
    if (qrFromUrl != null) {
      return AppAuthState(
        stage: AppFlowStage.customerHome,
        session: AuthSession.guest(),
      );
    }

    return AppAuthState(
      stage: AppFlowStage.splash,
      session: AuthSession.guest(),
    );
  }

  void completeSplash() {
    if (state.stage == AppFlowStage.splash) {
      state = state.copyWith(stage: AppFlowStage.onboarding, clearError: true);
    }
  }

  void finishOnboarding() {
    state = state.copyWith(stage: AppFlowStage.signIn, clearError: true);
  }

  void replayOnboarding() {
    state = state.copyWith(stage: AppFlowStage.onboarding, clearError: true);
  }

  void continueAsGuest() {
    ApiClient().setAuthToken(null);
    final hasQr = ref.read(customerProvider).hasValidContext;
    state = state.copyWith(
      stage: hasQr ? AppFlowStage.customerHome : AppFlowStage.scanQr,
      session: AuthSession.guest(),
      clearError: true,
    );
  }

  void openScanQr() {
    state = state.copyWith(stage: AppFlowStage.scanQr, clearError: true);
  }

  void openSignIn() {
    state = state.copyWith(stage: AppFlowStage.signIn, clearError: true);
  }

  void openKds() {
    state = state.copyWith(stage: AppFlowStage.kitchenKds, clearError: true);
  }

  void openQrTableSheet() {
    state = state.copyWith(stage: AppFlowStage.qrTableSheet, clearError: true);
  }

  void openCustomerApp() {
    final hasQr = ref.read(customerProvider).hasValidContext;
    state = state.copyWith(
      stage: hasQr ? AppFlowStage.customerHome : AppFlowStage.scanQr,
      clearError: true,
    );
  }

  void enterCustomerHomeAfterScan() {
    state = state.copyWith(stage: AppFlowStage.customerHome, clearError: true);
  }

  void toggleDarkMode() {
    state = state.copyWith(isDarkMode: !state.isDarkMode);
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  Future<bool> login({
    required String username,
    required String password,
    bool openKdsOnStaff = false,
  }) async {
    final trimmedUser = username.trim();
    if (trimmedUser.isEmpty || password.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Username dan password wajib diisi.',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final response = await ApiClient().dio.post(
        '/auth/login',
        data: {
          'username': trimmedUser,
          'password': password,
        },
      );

      final data = response.data as Map<String, dynamic>;
      final session = AuthSession.fromLoginResponse(data);
      ApiClient().setAuthToken(session.token);

      final hasQr = ref.read(customerProvider).hasValidContext;
      final nextStage = (openKdsOnStaff && session.isStaff)
          ? AppFlowStage.kitchenKds
          : (session.isStaff
              ? AppFlowStage.kitchenKds
              : (hasQr ? AppFlowStage.customerHome : AppFlowStage.scanQr));

      state = state.copyWith(
        isLoading: false,
        session: session,
        stage: nextStage,
        clearError: true,
      );
      return true;
    } on DioException catch (e) {
      String msg = 'Gagal masuk. Periksa username/password Anda.';
      final resData = e.response?.data;
      if (resData is Map &&
          (resData['detail'] != null || resData['message'] != null)) {
        msg = (resData['detail'] ?? resData['message']).toString();
      } else if (e.response == null) {
        msg =
            'Tidak dapat terhubung ke server backend (${ApiClient().dio.options.baseUrl}).';
      }
      state = state.copyWith(isLoading: false, errorMessage: msg);
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Terjadi kesalahan: $e',
      );
      return false;
    }
  }

  void logout() {
    ApiClient().setAuthToken(null);
    state = state.copyWith(
      session: AuthSession.guest(),
      stage: AppFlowStage.signIn,
      clearError: true,
    );
  }
}

final authProvider =
    NotifierProvider<AuthNotifier, AppAuthState>(AuthNotifier.new);
