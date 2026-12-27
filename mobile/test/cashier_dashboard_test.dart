import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_order_app/core/network/api_client.dart';
import 'package:qr_order_app/features/auth/models/auth_session.dart';
import 'package:qr_order_app/features/auth/providers/auth_provider.dart';
import 'package:qr_order_app/features/auth/screens/staff_dashboard.dart';

class _Cashier extends AuthNotifier {
  @override
  AppAuthState build() => const AppAuthState(
    stage: AppFlowStage.cashier,
    grant: StaffRoleInfo(outletId: 1, role: 'CASHIER'),
  );
}

void main() {
  testWidgets('Cashier refreshes the loaded window and stops after disposal', (
    tester,
  ) async {
    final requests = <Map<String, dynamic>>[];
    final mock = InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options.queryParameters);
        final limit = options.queryParameters['limit'] as int;
        final start = options.queryParameters['cursor'] == null ? 0 : 20;
        handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: {
              'data': {
                'data': List.generate(
                  limit,
                  (i) => {
                    'id': (start + i).toString().padLeft(8, '0'),
                    'status': 'PAID',
                  },
                ),
                'nextCursor': 'older',
              },
            },
          ),
        );
      },
    );
    final client = ApiClient().dio;
    client.interceptors.add(mock);
    addTearDown(() => client.interceptors.remove(mock));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(_Cashier.new)],
        child: const MaterialApp(home: StaffDashboard()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(requests.map((r) => r['limit']), [20, 20]);
    final older = find.text('Pesanan sebelumnya');
    await tester.scrollUntilVisible(older, 450);
    await tester.pumpAndSettle();
    await tester.tap(older);
    await tester.pumpAndSettle();
    expect(requests.last['cursor'], 'older');
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(requests.last, {'outletId': 1, 'limit': 40});
    await tester.pumpWidget(const SizedBox.shrink());
    final count = requests.length;
    await tester.pump(const Duration(seconds: 8));
    expect(requests, hasLength(count));
  });
}
