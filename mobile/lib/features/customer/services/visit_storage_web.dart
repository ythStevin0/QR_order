import 'dart:js_interop';
import 'dart:ui_web' as web;

void preserveQrFragment() {
  // This fragment belongs to the printed QR, not the Flutter navigator.
  if (Uri.base.fragment.startsWith('qr=')) web.urlStrategy = null;
}

@JS('history.replaceState')
external void _replaceState(JSAny? state, String title, String url);

void saveVisitUrl(String url) => _replaceState(null, '', url);

@JS('sessionStorage.getItem')
external String? readVisit(String key);

@JS('sessionStorage.setItem')
external void saveVisit(String key, String token);
