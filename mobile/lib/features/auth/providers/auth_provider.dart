import 'dart:async';

import 'session_store.dart';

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
  admin,
  cashier,
  restoring,
  qrTableSheet,
}

class AppAuthState {
  final AppFlowStage stage;
  final AuthSession session;
  final StaffRoleInfo? grant;
  final bool isDarkMode;
  final bool isLoading;
  final String? errorMessage;

  const AppAuthState({
    this.stage = AppFlowStage.splash,
    this.grant,
    this.session = const AuthSession(),
    this.isDarkMode = false,
    this.isLoading = false,
    this.errorMessage,
  });

  AppAuthState copyWith({
    AppFlowStage? stage,
    StaffRoleInfo? grant,
    AuthSession? session,
    bool? isDarkMode,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppAuthState(
      stage: stage ?? this.stage,
      grant: grant ?? this.grant,
      session: session ?? this.session,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final entryUriProvider = Provider<Uri>((ref) => Uri.base);
final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());

class AuthNotifier extends Notifier<AppAuthState> {
  final _client = ApiClient();
  Timer? _expiry;

  @override
  AppAuthState build() {
    final uri = ref.watch(entryUriProvider);
    final screen = uri.queryParameters['screen']?.toLowerCase();
    _client.onUnauthorized = _expired;
    ref.onDispose(() {
      _expiry?.cancel();
      _client.onUnauthorized = null;
    });
    if (QrPayloadParser.fromUri(uri) != null) {
      return const AppAuthState(stage: AppFlowStage.customerHome);
    }
    Future.microtask(() => _restore(screen));
    return const AppAuthState(stage: AppFlowStage.restoring);
  }

  Future<void> _restore(String? screen) async {
    if (!ref.mounted) return;
    final store = ref.read(sessionStoreProvider);
    final token = await store.read();
    if (!ref.mounted) return;
    if (token != null && token.isNotEmpty) {
      try {
        final response = await _client.dio.get(
          '/auth/me',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
        if (ref.mounted) {
          _start(AuthSession.fromLoginResponse(response.data), token);
        }
        return;
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) await store.save(null);
      } on FormatException {
        await store.save(null);
      } on TypeError {
        await store.save(null);
      }
    }
    if (!ref.mounted) return;
    state = AppAuthState(
      stage:
          screen == 'kds' ||
              screen == 'admin' ||
              screen == 'qr' ||
              screen == 'qr-codes' ||
              screen == 'cashier' ||
              token != null
          ? AppFlowStage.signIn
          : AppFlowStage.splash,
    );
  }

  void _start(AuthSession session, String token) {
    _client.setAuthToken(token);
    _expiry?.cancel();
    _expiry = Timer(session.expiresAt!.difference(DateTime.now()), _expired);
    state = AppAuthState(session: session, isDarkMode: state.isDarkMode);
    final screen = ref.read(entryUriProvider).queryParameters['screen']?.toLowerCase();
    if (screen == 'qr' || screen == 'qr-codes') {
      for (final role in session.roles) {
        if (role.role == 'ADMIN' || role.role == 'CASHIER') {
          state = state.copyWith(stage: AppFlowStage.qrTableSheet, grant: role);
          return;
        }
      }
    }
    selectRole(session.roles.first);
  }

  void openTableSheet() {
    if (state.grant?.role == 'ADMIN' || state.grant?.role == 'CASHIER') {
      state = state.copyWith(stage: AppFlowStage.qrTableSheet);
    }
  }

  void selectRole(StaffRoleInfo grant) {
    if (!state.session.roles.contains(grant)) return;
    final next = switch (grant.role) {
      'ADMIN' => AppFlowStage.admin,
      'CASHIER' => AppFlowStage.cashier,
      'KITCHEN' => AppFlowStage.kitchenKds,
      _ => throw StateError('Peran tidak dikenal'),
    };
    state = state.copyWith(stage: next, grant: grant, clearError: true);
  }

  void openStaffHome() {
    final grant = state.grant;
    if (grant != null) selectRole(grant);
  }

  void openCashier() {
    if (state.grant?.role == 'ADMIN' || state.grant?.role == 'CASHIER') {
      state = state.copyWith(stage: AppFlowStage.cashier);
    }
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
    if (state.grant?.role == 'ADMIN' || state.grant?.role == 'KITCHEN') {
      state = state.copyWith(stage: AppFlowStage.kitchenKds, clearError: true);
    } else if (!state.session.isAuthenticated) {
      state = state.copyWith(
        stage: AppFlowStage.signIn,
        errorMessage: 'Masuk dengan akun dapur atau admin untuk membuka KDS.',
      );
    }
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
  }) async {
    if (state.isLoading || state.session.isAuthenticated) return false;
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
        data: {'username': trimmedUser, 'password': password},
      );

      final data = response.data as Map<String, dynamic>;
      final session = AuthSession.fromLoginResponse(data);
      final token = data['token'] as String;
      if (!ref.mounted || token.isEmpty) return false;
      await ref.read(sessionStoreProvider).save(token);
      if (!ref.mounted) return false;
      _start(session, token);
      return true;
    } on DioException catch (e) {
      final msg = switch (e.response?.statusCode) {
        401 => 'Username atau password salah, atau akun tidak aktif.',
        429 => 'Terlalu banyak percobaan. Coba lagi dalam satu menit.',
        _ => 'Tidak dapat masuk. Periksa koneksi ke server.',
      };
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: msg);
      }
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Sesi staf tidak valid. Silakan masuk kembali.',
        );
      }
    }
    return false;
  }

  void _expired() {
    if (ref.mounted && state.session.isAuthenticated) {
      _clear('Sesi atau hak akses telah berakhir. Silakan masuk kembali.');
    }
  }

  Future<void> _clear([String? message]) async {
    _expiry?.cancel();
    _client.setAuthToken(null);
    state = AppAuthState(
      stage: AppFlowStage.signIn,
      isDarkMode: state.isDarkMode,
      errorMessage: message,
      isLoading: true,
    );
    await ref.read(sessionStoreProvider).save(null);
    if (ref.mounted) {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> logout() async {
    final token = _client.authToken;
    final cleared = _clear();
    if (token != null) {
      try {
        await _client.dio.post(
          '/auth/logout',
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
      } on DioException {
        // Local logout also works while offline.
      }
    }
    await cleared;
  }
}

final authProvider = NotifierProvider<AuthNotifier, AppAuthState>(
  AuthNotifier.new,
);
