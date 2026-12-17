import 'package:flutter/foundation.dart';

class ApiConstants {
  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// Resolves the backend REST API base URL dynamically:
  /// - Uses `--dart-define=API_BASE_URL=...` when provided.
  /// - On Web (:3001 or :5173), uses same-origin `/api/v1` proxy so phones on
  ///   Wi-Fi LAN connect over a single port without localhost/CORS issues.
  /// - On Web (other dev ports like `flutter run`), uses `Uri.base.host:8080`.
  /// - On Android Emulator defaults to `10.0.2.2:8080` (changeable in Settings).
  static String get baseUrl {
    if (_envApiBaseUrl.trim().isNotEmpty) {
      return _envApiBaseUrl.trim();
    }
    if (kIsWeb) {
      final uri = Uri.base;
      final host = uri.host.isEmpty ? 'localhost' : uri.host;
      if (uri.scheme == 'https' || uri.port == 3001 || uri.port == 5173) {
        return '${uri.origin}/api/v1';
      }
      final scheme = uri.scheme == 'https' ? 'https' : 'http';
      return '$scheme://$host:8080/api/v1';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080/api/v1';
    }
    return 'http://localhost:8080/api/v1';
  }

  /// Base origin used when generating scannable table QR URLs.
  static String get defaultWebOrigin {
    if (kIsWeb && Uri.base.host.isNotEmpty) {
      return Uri.base.origin;
    }
    return 'http://192.168.100.193:3001';
  }

  static const int defaultOutletId = 1;
}
