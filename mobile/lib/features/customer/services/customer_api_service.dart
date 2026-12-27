import 'dart:math';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../models/customer_models.dart';

class CustomerCatalogData {
  final OutletContextModel? context;
  final List<CustomerMenuItem> menu;
  final List<String> availableTables;
  final String? invalidContextError;

  const CustomerCatalogData({
    required this.context,
    required this.menu,
    required this.availableTables,
    this.invalidContextError,
  });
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

      return CustomerCatalogData(
        context: parsedCtx,
        menu: rawMenu
            .map((e) => CustomerMenuItem.fromJson(e as Map<String, dynamic>))
            .where((item) => item.isAvailable)
            .toList(),
        availableTables: tables,
      );
    } catch (error) {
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

  Future<CustomerOrderModel> createOrder({
    required int outletId,
    required String orderType,
    String? tableNumber,
    String? customerName,
    String? notes,
    required List<CustomerCartItem> items,
  }) async {
    try {
      final payload = {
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
        _pendingToken = _secret();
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
