import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_order_app/core/utils/qr_code_matrix.dart';
import 'package:qr_order_app/main.dart';
import 'package:qr_order_app/features/kitchen/screens/kitchen_screen.dart';
import 'package:qr_order_app/features/auth/providers/auth_provider.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:qr_order_app/features/customer/models/customer_models.dart';
import 'package:qr_order_app/features/customer/providers/customer_provider.dart';
import 'package:qr_order_app/features/customer/services/customer_api_service.dart';
import 'package:qr_order_app/features/customer/widgets/order_summary.dart';
import 'package:qr_order_app/features/kitchen/models/kitchen_order.dart';
import 'package:qr_order_app/features/kitchen/providers/kitchen_provider.dart';

class TestKitchenNotifier extends KitchenNotifier {
  final KitchenState initialState;

  TestKitchenNotifier([this.initialState = const KitchenState(isLoading: false)]);

  @override
  KitchenState build() {
    return initialState;
  }

  @override
  void startAutoPolling() {
    // Disable timer in tests
  }
}

class FakeCustomerApiService extends CustomerApiService {
  static const List<String> _validTables = ['01', '05', '08', '15'];

  @override
  Future<CustomerCatalogData> fetchCatalog({
    required int outletId,
    required String orderType,
    required String tableNumber,
    String? tableCode,
  }) async {
    if (orderType == 'DINE_IN' &&
        tableNumber.isNotEmpty &&
        !_validTables.contains(tableNumber)) {
      return CustomerCatalogData(
        context: null,
        menu: const [],
        availableTables: _validTables,
        invalidContextError:
            'QR Meja "$tableNumber" tidak terdaftar di Outlet #$outletId.',
      );
    }

    return CustomerCatalogData(
      context: OutletContextModel(
        outletId: outletId,
        outletName: 'Outlet Utama',
        outletIsOpen: true,
        taxRate: 1000,
        serviceChargeRate: 500,
        tableNumber: orderType == 'DINE_IN' ? tableNumber : null,
        tableIsActive: tableNumber.isNotEmpty,
      ),
      menu: const [
        CustomerMenuItem(
          id: 3,
          name: 'Mie Gacoan (Pedas Manis)',
          category: 'Mie Pedas',
          description: 'Mie pedas manis favorit.',
          price: 15500,
        ),
        CustomerMenuItem(
          id: 4,
          name: 'Pangsit Goreng (Isi 3)',
          category: 'Dimsum & Camilan',
          description: 'Pangsit renyah isi ayam.',
          price: 12000,
        ),
      ],
      availableTables: _validTables,
    );
  }
}

KitchenOrder _buildOrder({
  required String id,
  required String status,
  String? notes,
  int itemCount = 1,
}) {
  return KitchenOrder(
    id: id,
    outletId: 1,
    orderType: 'TAKE_AWAY',
    queueNumber: 7,
    customerName: 'Budi',
    subtotal: 15000 * itemCount,
    taxAmount: 1500 * itemCount,
    serviceCharge: 750 * itemCount,
    total: 17250 * itemCount,
    status: status,
    notes: notes,
    version: 1,
    createdAt: DateTime.now(),
    items: List.generate(
      itemCount,
      (i) => KitchenOrderItem(
        id: i + 1,
        menuItemId: i + 1,
        itemName: 'Menu Item ${i + 1}',
        unitPrice: 15000,
        quantity: 1,
        subtotal: 15000,
        notes: i == 0 ? 'Level 2' : null,
      ),
    ),
  );
}

void main() {
  testWidgets('Busy checkout lets guests retry the quote without resubmitting',
      (tester) async {
    var attempts = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        quoteProvider.overrideWith((ref) async {
          if (++attempts == 1) throw CheckoutBusy();
          return OrderQuote.fromJson({
            'subtotal': 20000,
            'discountAmount': 2000,
            'promotionName': 'Hemat',
            'taxAmount': 1800,
            'serviceCharge': 900,
            'total': 20700,
          });
        }),
      ],
      child: const MaterialApp(home: Scaffold(body: OrderSummary())),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tunggu 2 detik'), findsOneWidget);
    expect(find.text('Total Pembayaran'), findsNothing);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Promo Hemat'), findsOneWidget);
    expect(find.text('Total Pembayaran'), findsOneWidget);
  });

  test('Checkout only offers QRIS when enabled by the server', () {
    final context = <String, dynamic>{
      'outletId': 1,
      'outletName': 'Outlet',
      'outletIsOpen': true,
      'taxRate': 0,
      'serviceChargeRate': 0,
    };
    expect(OutletContextModel.fromJson(context).qrisEnabled, isFalse);
    expect(OutletContextModel.fromJson(context).tableIsActive, isFalse);
    context['qrisEnabled'] = true;
    expect(OutletContextModel.fromJson(context).qrisEnabled, isTrue);
  });

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('KDS deep link asks guests to sign in', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [entryUriProvider.overrideWithValue(Uri.parse('https://example.org/?screen=kds'))],
      child: const QrOrderKitchenApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Masuk Akun'), findsOneWidget);
    expect(find.byType(KitchenScreen), findsNothing);
  });

  const code = '12345678-1234-4234-8234-123456789abc';
  test('Only complete table QR links can open dine-in sessions',
      () {
    for (final raw in ['05', 'MEJA:1:05', 'M05', 'https://example.org/?outlet=1&table=05']) {
      expect(QrPayloadParser.parseRaw(raw), isNull);
    }
    final fromQuery = QrPayloadParser.parseRaw(
      QrPayloadParser.buildQrUrl(baseOrigin: 'https://example.org', outletId: 1,
          orderType: 'DINE_IN', tableNumber: '05', tableCode: code),
    );
    expect(fromQuery?.tableCode, code);
    expect(fromQuery?.outletId, 1);
    expect(fromQuery?.orderType, 'DINE_IN');
    expect(fromQuery?.tableNumber, '05');

    final fromPath = QrPayloadParser.parseRaw(
      'https://example.org/o/2/meja/7#qr=$code',
    );
    expect(fromPath?.outletId, 2);
    expect(fromPath?.orderType, 'DINE_IN');
    expect(fromPath?.tableNumber, '07');

    final takeaway = QrPayloadParser.parseRaw(
      'http://192.168.100.193:3001/?outlet=1&type=takeaway',
    );
    expect(takeaway?.orderType, 'TAKE_AWAY');
    expect(takeaway?.tableNumber, '');

    final qrMatrix = QrCodeMatrix.encode(
      'http://192.168.100.193:3001/?outlet=1&table=05',
    );
    expect(qrMatrix.size, greaterThanOrEqualTo(29));
    // Top-left finder corner (0,0) and center (3,3) must be dark
    expect(qrMatrix.modules[0][0], isTrue);
    expect(qrMatrix.modules[3][3], isTrue);
  });

  testWidgets('Kitchen App smoke test and online indicator',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kitchenProvider.overrideWith(() => TestKitchenNotifier()),
        ],
        child: const MaterialApp(home: KitchenScreen()),
      ),
    );

    expect(find.byType(KitchenScreen), findsOneWidget);
    expect(find.text('Layar Dapur (KDS)'), findsOneWidget);
    expect(find.text('Outlet Utama • Terhubung (Auto-Sync)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Kitchen App renders PAID, PREPARING, and READY orders without overflow',
      (WidgetTester tester) async {
    final orders = [
      _buildOrder(id: 'o1', status: 'PAID', notes: 'Pisah sambal', itemCount: 6),
      _buildOrder(id: 'o2', status: 'PREPARING'),
      _buildOrder(id: 'o3', status: 'READY'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kitchenProvider.overrideWith(
            () => TestKitchenNotifier(
              KitchenState(orders: orders, isLoading: false),
            ),
          ),
        ],
        child: const MaterialApp(home: KitchenScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mulai Masak'), findsOneWidget);
    expect(find.text('Tandai Siap Saji'), findsOneWidget);
    expect(find.text('Selesai Diantar'), findsOneWidget);
    expect(find.text('Catatan Pesanan: Pisah sambal'), findsOneWidget);

    await tester.tap(find.text('Siap Saji'));
    await tester.pumpAndSettle();
    expect(find.text('Selesai Diantar'), findsOneWidget);
    expect(find.text('Mulai Masak'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Kitchen App shows offline banner when disconnected with cached orders',
      (WidgetTester tester) async {
    final orders = [_buildOrder(id: 'o1', status: 'PAID')];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kitchenProvider.overrideWith(
            () => TestKitchenNotifier(
              KitchenState(orders: orders, isOffline: true, isLoading: false),
            ),
          ),
        ],
        child: const MaterialApp(home: KitchenScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Outlet Utama • Terputus dari Server'), findsOneWidget);
    expect(
      find.text(
        'Koneksi ke server terputus — mencoba menyambung ulang secara otomatis...',
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'Customer UI flow navigates Splash -> Onboarding -> SignIn -> Scan QR -> Dynamic Meja 05 Home',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerApiServiceProvider.overrideWithValue(FakeCustomerApiService()),
          kitchenProvider.overrideWith(() => TestKitchenNotifier()),
        ],
        child: const QrOrderKitchenApp(),
      ),
    );

    await tester.pump();
    // 1. Splash Screen
    expect(find.text('QR Order'), findsOneWidget);

    // Advance 1.2s timer -> Onboarding Screen
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();
    expect(find.text('Pilih Menu Favoritmu!'), findsOneWidget);

    // Skip Onboarding -> Sign In Screen (verify Scan QR Meja replaces Meja 12)
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk Akun'), findsOneWidget);
    expect(find.text('Scan QR Meja'), findsOneWidget);
    expect(find.text('Daftar QR'), findsNothing);
    expect(find.text('Meja 12'), findsNothing);

    // Skip Sign In -> Scan QR Screen (since no QR was scanned yet)
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Pindai Barcode / QR Meja Anda'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '05');
    await tester.tap(find.text('Buka Meja'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nomor meja saja tidak berlaku'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'https://example.org/?outlet=1&table=99#qr=$code');
    await tester.tap(find.text('Buka Meja'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tidak terdaftar'), findsOneWidget);

    expect(find.text('Meja 05'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'https://example.org/?outlet=1&table=05#qr=$code');
    await tester.tap(find.text('Buka Meja'));
    await tester.pumpAndSettle();
    expect(find.text('Mau Makan Apa Hari Ini?'), findsOneWidget);
    expect(find.text('Outlet Utama • Meja 05'), findsOneWidget);
    expect(find.text('M05'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
