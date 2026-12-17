import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_order_app/core/network/api_client.dart';
import 'package:qr_order_app/features/auth/providers/auth_provider.dart';
import 'package:qr_order_app/features/auth/providers/session_store.dart';

Future<void> waitForSession(ProviderContainer container) async {
  final ready = Completer<void>();
  final listener = container.listen(authProvider, (_, next) {
    if (!ready.isCompleted && next.stage != AppFlowStage.restoring) {
      ready.complete();
    }
  }, fireImmediately: true);
  await ready.future.timeout(const Duration(seconds: 5));
  listener.close();
}

void main() {
  for (final entry in {
    'ADMIN': AppFlowStage.admin,
    'CASHIER': AppFlowStage.cashier,
    'KITCHEN': AppFlowStage.kitchenKds,
  }.entries) {
    test('Login, restore session and logout for ${entry.key}', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = ApiClient();
      final calls = <String>[];
      final mock = InterceptorsWrapper(
        onRequest: (options, handler) {
          calls.add(options.path);
          if (options.path != '/auth/login') {
            expect(options.headers['Authorization'], 'Bearer test-token');
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                if (options.path == '/auth/login') 'token': 'test-token',
                'username': 'staff',
                'displayName': 'Staff',
                'expiresAt': DateTime.now()
                    .add(const Duration(hours: 1))
                    .toIso8601String(),
                'roles': [
                  {'role': entry.key, 'outletId': 7},
                ],
              },
            ),
          );
        },
      );
      api.dio.interceptors.add(mock);
      addTearDown(() {
        api.dio.interceptors.remove(mock);
        api.setAuthToken(null);
      });

      final first = ProviderContainer();
      final auth = first.read(authProvider.notifier);
      await waitForSession(first);
      expect(await auth.login(username: 'staff', password: 'sample'), isTrue);
      expect(first.read(authProvider).stage, entry.value);
      expect(first.read(authProvider).grant?.outletId, 7);
      if (entry.key == 'CASHIER') {
        auth.openKds();
        expect(first.read(authProvider).stage, AppFlowStage.cashier);
      }
      first.dispose();
      api.setAuthToken(null);

      final restored = ProviderContainer();
      addTearDown(restored.dispose);
      final actions = restored.read(authProvider.notifier);
      await waitForSession(restored);
      expect(restored.read(authProvider).stage, entry.value);
      await actions.logout();
      expect(restored.read(authProvider).stage, AppFlowStage.signIn);
      expect(api.authToken, isNull);
      expect(await SessionStore().read(), isNull);
      expect(calls, ['/auth/login', '/auth/me', '/auth/logout']);
    });
  }
}
