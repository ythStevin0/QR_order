import 'dart:js_interop';

@JS('QrOrderScanner.scanLive')
external JSPromise<JSString?> _jsScanLive();

@JS('QrOrderScanner.scanPhoto')
external JSPromise<JSString?> _jsScanPhoto();

@JS('QrOrderScanner.isAvailable')
external JSBoolean _jsIsAvailable();

class WebQrScanResult {
  final String? code;
  final String? error;
  final bool cancelled;

  const WebQrScanResult({
    this.code,
    this.error,
    this.cancelled = false,
  });
}

class WebQrScanner {
  static bool get isSupported {
    try {
      return _jsIsAvailable().toDart;
    } catch (_) {
      return false;
    }
  }

  static Future<WebQrScanResult> _parseJsResponse(
    Future<JSString?> future,
  ) async {
    try {
      final raw = (await future)?.toDart ?? '';
      if (raw.isEmpty || raw == '__CANCELLED__') {
        return const WebQrScanResult(cancelled: true);
      }
      if (raw.startsWith('__ERROR__:')) {
        return WebQrScanResult(error: raw.substring('__ERROR__:'.length));
      }
      return WebQrScanResult(code: raw);
    } catch (e) {
      return WebQrScanResult(error: 'Gagal mengakses pemindai kamera: $e');
    }
  }

  static Future<WebQrScanResult> scanLiveCamera() {
    return _parseJsResponse(_jsScanLive().toDart);
  }

  static Future<WebQrScanResult> scanFromPhotoCapture() {
    return _parseJsResponse(_jsScanPhoto().toDart);
  }
}
