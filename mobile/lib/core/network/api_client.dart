import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/api_constants.dart';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  late final Dio dio;
  String? _authToken;

  String? get authToken => _authToken;

  ApiClient._internal() {
    dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (!_allowsTransport(options.uri)) {
            handler.reject(
              DioException(
                requestOptions: options,
                message: 'Koneksi HTTPS diperlukan untuk layanan ini.',
              ),
            );
            return;
          }
          handler.next(options);
        },
        onError: (error, handler) {
          final status = error.response?.statusCode;
          if ((status == 401 || status == 403) &&
              _authToken != null &&
              error.requestOptions.headers['Authorization'] ==
                  'Bearer $_authToken') {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  void Function()? onUnauthorized;
  static const _baseKey = 'kitchen_api_base_url';

  Future<void> restoreBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_baseKey);
    if (saved != null && _validBase(saved)) dio.options.baseUrl = saved;
  }

  bool _allowsTransport(Uri uri) {
    const allowLan = bool.fromEnvironment('ALLOW_LAN_HTTP');
    return uri.scheme == 'https' ||
        (uri.scheme == 'http' &&
            (kDebugMode ||
                (allowLan && kIsWeb && uri.origin == Uri.base.origin) ||
                uri.host == 'localhost' ||
                uri.host == '127.0.0.1'));
  }

  bool _validBase(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        _allowsTransport(uri) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }

  Future<bool> updateBaseUrl(String url) async {
    if (!_validBase(url) || _authToken != null) return false;
    dio.options.baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseKey, url);
    return true;
  }

  void setAuthToken(String? token) {
    _authToken = token;
    if (token != null && token.trim().isNotEmpty) {
      dio.options.headers['Authorization'] = 'Bearer ${token.trim()}';
    } else {
      dio.options.headers.remove('Authorization');
    }
  }
}
