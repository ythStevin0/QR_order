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
  static bool get isSupported => false;

  static Future<WebQrScanResult> scanLiveCamera() async {
    return const WebQrScanResult(
      error:
          'Pemindai kamera web hanya aktif di browser. Gunakan kamera bawaan HP Anda untuk scan kode QR meja, atau pilih input kode meja di bawah.',
    );
  }

  static Future<WebQrScanResult> scanFromPhotoCapture() async {
    return const WebQrScanResult(
      error:
          'Pemindai foto QR hanya aktif di browser mobile. Silakan pindai QR meja dari aplikasi Kamera HP Anda.',
    );
  }
}
