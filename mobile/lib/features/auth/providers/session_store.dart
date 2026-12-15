import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';

class SessionStore {
  static const _storage = FlutterSecureStorage();

  // Never reuse a token when changing backend origins.
  String get _key => 'staff_session:${ApiClient().dio.options.baseUrl}';

  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  Future<bool> save(String? token) async {
    try {
      if (token == null) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: token);
      }
      return true;
    } catch (_) {
      // Some LAN browsers lack Web Crypto. Never fall back to plaintext.
      return false;
    }
  }
}
