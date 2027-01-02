import 'dart:math';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../models/customer_models.dart';
import 'visit_storage_stub.dart' if (dart.library.js_interop) 'visit_storage_web.dart';

class CustomerCatalogData {
  final OutletContextModel? context;
  final List<CustomerMenuItem> menu;
  final List<String> availableTables;
  final String? invalidContextError;
  final CustomerOrderModel? activeOrder;

  const CustomerCatalogData({
    required this.context,
    required this.menu,
    required this.availableTables,
    this.invalidContextError,
    this.activeOrder,
  });
}

class CheckoutBusy implements Exception {
  @override
  String toString() => 'Layanan pemesanan sedang sibuk. Tunggu 2 detik.';
}

class PriceChanged implements Exception {
  @override
  String toString() => 'Promo atau harga berubah. Periksa total terbaru dan konfirmasi lagi.';
}

class CustomerApiService {
  final Dio _dio = ApiClient().dio;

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

  final _random = Random.secure();
  String _secret() => List.generate(
    32,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  final Map<String, String> _tokens = {};
  final Map<String, String> _visits = {};

  String _visit(int outlet, String table) {
    final key = _sessionKey('visit:$outlet:$table');
    return _visits.putIfAbsent(key, () {
      final token = _secret();
      try {
        final existing = readVisit(key);
        if (existing != null && RegExp(r'^[a-f0-9]{64}$').hasMatch(existing)) return existing;
        saveVisit(key, token);
      } catch (_) {
        // Storage may be disabled. The in-memory token still works in this page.
      }
      return token;
    });
  }
  String? _pendingBody;
  String? _pendingKey;
  String? _pendingToken;

  String _sessionKey(String id) => '${_dio.options.baseUrl}|$id';

  Options _guest(String id) =>
      Options(headers: {'X-Order-Token': _tokens[_sessionKey(id)] ?? ''});

  void finishCheckout() {
    _pendingBody = null;
    _pendingKey = null;
    _pendingToken = null;
  }

  Future<List<String>> fetchActiveTables(int outletId) async {
    final res = await _dio.get('/outlets/$outletId/tables');
    return (res.data['data'] as List)
        .map((entry) => entry['tableNumber'] as String)
        .where((table) => table.trim().isNotEmpty)
        .toList();
  }

  Future<CustomerCatalogData> fetchCatalog({
    required int outletId,
    required String orderType,
    required String tableNumber,
    String? tableCode,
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

      if (parsedCtx.outletId != outletId || !parsedCtx.outletIsOpen) {
        return const CustomerCatalogData(
          context: null,
          menu: [],
          availableTables: [],
          invalidContextError: 'Outlet tidak tersedia atau sedang tutup.',
        );
      }
      if (orderType == 'DINE_IN' &&
          cleanTable.isNotEmpty &&
          (!parsedCtx.tableIsActive || parsedCtx.tableNumber != cleanTable)) {
        return CustomerCatalogData(
          context: null,
          menu: const [],
          availableTables: tables,
          invalidContextError:
              'QR Meja $cleanTable sedang tidak aktif di outlet ini.',
        );
      }

      CustomerOrderModel? restored;
      if (orderType == 'DINE_IN') {
        if (tableCode == null) {
          return const CustomerCatalogData(
            context: null, menu: [], availableTables: [],
            invalidContextError: 'QR Meja tidak lengkap. Pindai QR terbaru dari staf.',
          );
        }
        final token = _visit(outletId, cleanTable);
        final visit = await _dio.post('$contextPath/open', options: Options(
          headers: {'X-Table-Code': tableCode, 'X-Order-Token': token},
        ));
        final orderId = visit.data['data']?['orderId'] as String?;
        if (orderId != null) {
          _tokens[_sessionKey(orderId)] = token;
          restored = await getOrderById(orderId);
        }
      }
      return CustomerCatalogData(
        context: parsedCtx,
        activeOrder: restored,
        menu: rawMenu
            .map((e) => CustomerMenuItem.fromJson(e as Map<String, dynamic>))
            .where((item) => item.isAvailable)
            .toList(),
        availableTables: tables,
      );
    } catch (error) {
      if (error is DioException && (error.response?.statusCode == 409 || error.response?.statusCode == 403)) {
        return CustomerCatalogData(
          context: null, menu: const [], availableTables: const [],
          invalidContextError: error.response?.statusCode == 409
              ? 'Meja sedang digunakan. Hubungi staf jika Anda sudah duduk di meja ini.'
              : 'QR Meja tidak berlaku. Pindai QR resmi yang ada di meja.',
        );
      }
      final unknownTable = error is DioException &&
          error.response?.statusCode == 404 &&
          orderType == 'DINE_IN' && cleanTable.isNotEmpty;
      return CustomerCatalogData(
        context: null,
        menu: const [],
        availableTables: const [],
        invalidContextError: unknownTable
            ? 'QR Meja "$cleanTable" tidak terdaftar di Outlet #$outletId. Silakan pindai QR resmi di meja Anda.'
            : 'Menu tidak dapat dimuat. Periksa koneksi dan coba lagi.',
      );
    }
  }

  Future<OrderQuote> quote(int outlet, String type, List<CustomerCartItem> cart) async {
    try {
      final result = await _dio.post('/orders/quote', data: {
        'outletId': outlet, 'orderType': type,
        'items': [for (final item in cart)
          {'menuItemId': item.menuItem.id, 'quantity': item.quantity}],
      });
      return OrderQuote.fromJson(result.data['data']);
    } on DioException catch (e) {
      if (e.response?.statusCode == 503) throw CheckoutBusy();
      throw Exception(_extractError(e));
    }
  }

  Future<CustomerOrderModel> createOrder({
    required OrderQuote quote,
    required int outletId,
    required String orderType,
    String? tableNumber,
    String? customerName,
    String? notes,
    required List<CustomerCartItem> items,
  }) async {
    try {
      final payload = {
        'expectedPrice': {'promotionId': quote.promotionId, 'total': quote.total},
        'outletId': outletId,
        'orderType': orderType,
        'tableNumber': orderType == 'DINE_IN' ? tableNumber : null,
        'customerName': (customerName != null && customerName.trim().isNotEmpty)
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
      };
      final body = _sessionKey(jsonEncode(payload));
      if (body != _pendingBody) {
        _pendingKey = _secret();
        _pendingToken = orderType == 'DINE_IN' ? _visit(outletId, tableNumber!.trim()) : _secret();
        _pendingBody = body;
      }
      final token = _pendingToken!;
      final response = await _dio.post(
        '/orders',
        data: payload,
        options: Options(
          headers: {'Idempotency-Key': _pendingKey, 'X-Order-Token': token},
        ),
      );
      final data = response.data['data'] as Map<String, dynamic>;
      final order = CustomerOrderModel.fromJson(data);
      if (_tokens.length >= 20) _tokens.remove(_tokens.keys.first);
      _tokens[_sessionKey(order.id)] = token;
      return order;
    } on DioException catch (e) {
      final body = e.response?.data;
      if (e.response?.statusCode == 409 && body is Map &&
          body['type'] == 'https://qrorder.com/errors/price-changed') {
        throw PriceChanged();
      }
      throw Exception(_extractError(e));
    }
  }

  Future<CustomerOrderModel> getOrderById(String orderId) async {
    try {
      final response = await _dio.get(
        '/orders/$orderId',
        options: _guest(orderId),
      );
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
        options: _guest(orderId),
        data: {'provider': 'MIDTRANS'},
      );
      final data = response.data['data'] as Map<String, dynamic>;
      return CustomerPaymentModel.fromJson(data);
    } on DioException catch (e) {
      throw Exception(_extractError(e));
    }
  }
}
