import 'dart:math';
import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../models/customer_models.dart';

class CustomerCatalogData {
  final OutletContextModel? context;
  final List<CustomerMenuItem> menu;
  final List<String> availableTables;
  final bool isOfflineFallback;
  final String? invalidContextError;

  const CustomerCatalogData({
    required this.context,
    required this.menu,
    required this.availableTables,
    this.isOfflineFallback = false,
    this.invalidContextError,
  });
}

class CustomerApiService {
  final Dio _dio = ApiClient().dio;

  static final List<String> _fallbackTables = List.generate(
    20,
    (index) => (index + 1).toString().padLeft(2, '0'),
  );

  static const List<CustomerMenuItem> _fallbackMenu = [
    CustomerMenuItem(
      id: 1,
      name: 'Mie Hompimpa (Pedas Gurih)',
      category: 'Mie Pedas',
      description:
          'Mie kenyal pedas asin gurih dengan topping ayam cincang dan pangsit krispi.',
      price: 15000,
    ),
    CustomerMenuItem(
      id: 2,
      name: 'Mie Suit (Original Gurih)',
      category: 'Mie Pedas',
      description:
          'Mie original tanpa cabai dengan rasa asin gurih khas bumbu rahasia.',
      price: 15000,
    ),
    CustomerMenuItem(
      id: 3,
      name: 'Mie Gacoan (Pedas Manis)',
      category: 'Mie Pedas',
      description:
          'Mie pedas manis dengan taburan ayam cincang dan kerupuk pangsit renyah.',
      price: 15500,
    ),
    CustomerMenuItem(
      id: 4,
      name: 'Pangsit Goreng (Isi 3)',
      category: 'Dimsum & Camilan',
      description:
          'Pangsit renyah isi olahan daging ayam dan udang dengan saus asam manis.',
      price: 12000,
    ),
    CustomerMenuItem(
      id: 5,
      name: 'Udang Keju (Isi 3)',
      category: 'Dimsum & Camilan',
      description:
          'Olahan udang dengan lelehan keju mozarella di dalam, dibalut tepung roti renyah.',
      price: 14500,
    ),
    CustomerMenuItem(
      id: 6,
      name: 'Siomay Ayam (Isi 3)',
      category: 'Dimsum & Camilan',
      description:
          'Siomay kukus lembut daging ayam pilihan disajikan dengan saus bangkok.',
      price: 12500,
    ),
    CustomerMenuItem(
      id: 7,
      name: 'Es Gobak Sodor',
      category: 'Minuman Segar',
      description:
          'Es manis segar dengan campuran buah cincau, jeli, dan susu kental manis.',
      price: 9500,
    ),
    CustomerMenuItem(
      id: 8,
      name: 'Es Petak Umpet',
      category: 'Minuman Segar',
      description:
          'Minuman tropis buah belimbing dan jeruk nipis yang menyegarkan.',
      price: 9500,
    ),
    CustomerMenuItem(
      id: 9,
      name: 'Es Teh Manis',
      category: 'Minuman Segar',
      description:
          'Teh melati seduh harum dengan es batu segar pelepas dahaga.',
      price: 5000,
    ),
    CustomerMenuItem(
      id: 10,
      name: 'Air Mineral Prima 600ml',
      category: 'Minuman Segar',
      description: 'Air mineral murni dingin dan higienis.',
      price: 4500,
    ),
  ];

  String _extractError(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final detail = data['detail'] ?? data['message'];
      if (detail != null && detail.toString().trim().isNotEmpty) {
        return detail.toString();
      }
    }
    return e.message ?? 'Kesalahan jaringan';
  }

  String _generateIdempotencyKey() {
    final rand = Random();
    final randPart =
        List.generate(8, (_) => rand.nextInt(16).toRadixString(16)).join();
    return 'idem-fl-${DateTime.now().millisecondsSinceEpoch}-$randPart';
  }

  Future<List<String>> fetchActiveTables(int outletId) async {
    try {
      final res = await _dio.get('/outlets/$outletId/tables');
      final raw = (res.data['data'] ?? []) as List<dynamic>;
      final tables = raw
          .map((e) => (e as Map<String, dynamic>)['tableNumber']?.toString() ?? '')
          .where((t) => t.trim().isNotEmpty)
          .toList();
      return tables.isEmpty ? _fallbackTables : tables;
    } catch (_) {
      return _fallbackTables;
    }
  }

  Future<CustomerCatalogData> fetchCatalog({
    required int outletId,
    required String orderType,
    required String tableNumber,
  }) async {
    final cleanTable = tableNumber.trim();
    try {
      final contextPath = (orderType == 'DINE_IN' && cleanTable.isNotEmpty)
          ? '/outlets/$outletId/tables/${Uri.encodeComponent(cleanTable)}'
          : '/outlets/$outletId';

      final results = await Future.wait([
        _dio.get(contextPath),
        _dio.get('/outlets/$outletId/menu'),
        fetchActiveTables(outletId),
      ]);

      final ctxRes = results[0] as Response<dynamic>;
      final menuRes = results[1] as Response<dynamic>;
      final tables = results[2] as List<String>;

      final ctxJson =
          (ctxRes.data['data'] ?? ctxRes.data) as Map<String, dynamic>;
      final rawMenu = (menuRes.data['data'] ?? []) as List<dynamic>;
      final parsedCtx = OutletContextModel.fromJson(ctxJson);

      if (orderType == 'DINE_IN' &&
          cleanTable.isNotEmpty &&
          !parsedCtx.tableIsActive) {
        return CustomerCatalogData(
          context: null,
          menu: const [],
          availableTables: tables,
          invalidContextError:
              'QR Meja $cleanTable sedang tidak aktif di outlet ini.',
        );
      }

      return CustomerCatalogData(
        context: parsedCtx,
        menu: rawMenu
            .map((e) => CustomerMenuItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        availableTables: tables,
        isOfflineFallback: false,
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status != null && status >= 400 && status < 500) {
        final tables = await fetchActiveTables(outletId);
        return CustomerCatalogData(
          context: null,
          menu: const [],
          availableTables: tables,
          invalidContextError: orderType == 'DINE_IN' && cleanTable.isNotEmpty
              ? 'QR Meja "$cleanTable" tidak terdaftar di Outlet #$outletId. Silakan pindai QR resmi di meja Anda.'
              : _extractError(e),
        );
      }

      // Network offline fallback (only validate against known fallback tables 01..20)
      if (orderType == 'DINE_IN' &&
          cleanTable.isNotEmpty &&
          !_fallbackTables.contains(cleanTable)) {
        return CustomerCatalogData(
          context: null,
          menu: const [],
          availableTables: _fallbackTables,
          isOfflineFallback: true,
          invalidContextError:
              'QR Meja "$cleanTable" tidak dikenali. Silakan pindai ulang QR meja yang valid.',
        );
      }

      return CustomerCatalogData(
        context: OutletContextModel(
          outletId: outletId,
          outletName: 'Outlet Utama',
          outletIsOpen: true,
          taxRate: 1000,
          serviceChargeRate: 500,
          tableNumber: orderType == 'DINE_IN' ? cleanTable : null,
          tableIsActive: cleanTable.isNotEmpty,
        ),
        menu: _fallbackMenu,
        availableTables: _fallbackTables,
        isOfflineFallback: true,
      );
    } catch (_) {
      return CustomerCatalogData(
        context: OutletContextModel(
          outletId: outletId,
          outletName: 'Outlet Utama',
          outletIsOpen: true,
          taxRate: 1000,
          serviceChargeRate: 500,
          tableNumber: orderType == 'DINE_IN' ? cleanTable : null,
          tableIsActive: cleanTable.isNotEmpty,
        ),
        menu: _fallbackMenu,
        availableTables: _fallbackTables,
        isOfflineFallback: true,
      );
    }
  }

  Future<CustomerOrderModel> createOrder({
    required int outletId,
    required String orderType,
    String? tableNumber,
    String? customerName,
    String? notes,
    required List<CustomerCartItem> items,
  }) async {
    try {
      final response = await _dio.post(
        '/orders',
        data: {
          'outletId': outletId,
          'orderType': orderType,
          'tableNumber': orderType == 'DINE_IN' ? tableNumber : null,
          'customerName':
              (customerName != null && customerName.trim().isNotEmpty)
                  ? customerName.trim()
                  : null,
          'notes': (notes != null && notes.trim().isNotEmpty)
              ? notes.trim()
              : null,
          'items': items
              .map(
                (it) => {
                  'menuItemId': it.menuItem.id,
                  'quantity': it.quantity,
                  'notes': it.notes.trim().isEmpty ? null : it.notes.trim(),
                },
              )
              .toList(),
        },
        options: Options(
          headers: {'Idempotency-Key': _generateIdempotencyKey()},
        ),
      );

      final data = response.data['data'] as Map<String, dynamic>;
      return CustomerOrderModel.fromJson(data);
    } on DioException catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<CustomerOrderModel> getOrderById(String orderId) async {
    try {
      final response = await _dio.get('/orders/$orderId');
      final data = response.data['data'] as Map<String, dynamic>;
      return CustomerOrderModel.fromJson(data);
    } on DioException catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<CustomerPaymentModel> createQrisPayment(String orderId) async {
    try {
      final response = await _dio.post(
        '/orders/$orderId/payment',
        data: {'provider': 'MIDTRANS'},
      );
      final data = response.data['data'] as Map<String, dynamic>;
      return CustomerPaymentModel.fromJson(data);
    } on DioException catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<void> simulateQrisWebhook(String reference) async {
    try {
      await _dio.post(
        '/payments/webhook',
        data: {
          'reference': reference,
          'transactionStatus': 'settlement',
          'signatureKey': 'simulated-dev-signature',
        },
      );
    } on DioException catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<CustomerPaymentModel> payWithCash(
    String orderId,
    int tenderedAmount,
  ) async {
    try {
      final response = await _dio.post(
        '/orders/$orderId/payment/cash',
        data: {
          'cashierUserId': 1,
          'tenderedAmount': tenderedAmount,
        },
      );
      final data = response.data['data'] as Map<String, dynamic>;
      return CustomerPaymentModel.fromJson(data);
    } on DioException catch (e) {
      throw Exception(_extractError(e));
    }
  }

  Future<CustomerPaymentModel> payWithEdc(String orderId) async {
    try {
      final response = await _dio.post(
        '/orders/$orderId/payment/edc',
        data: {
          'bankName': 'BCA',
          'approvalCode':
              'APPR-${DateTime.now().millisecondsSinceEpoch % 10000}',
          'maskedCardNumber': '5210-XXXX-XXXX-1234',
          'cardType': 'DEBIT',
        },
      );
      final data = response.data['data'] as Map<String, dynamic>;
      return CustomerPaymentModel.fromJson(data);
    } on DioException catch (e) {
      throw Exception(_extractError(e));
    }
  }
}
