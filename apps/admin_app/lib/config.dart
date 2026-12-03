import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Resolves the backend base URL.
///
/// Override at build time with:
/// `flutter run --dart-define=PGMS_API_BASE_URL=http://192.168.1.5:8000/api/v1`
class AppConfig {
  const AppConfig._();

  static const _override = String.fromEnvironment('PGMS_API_BASE_URL');

  static String get apiBaseUrl {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb) return 'http://127.0.0.1:8000/api/v1';
    // The Android emulator reaches the host machine through 10.0.2.2.
    if (Platform.isAndroid) return 'http://10.0.2.2:8000/api/v1';
    return 'http://127.0.0.1:8000/api/v1';
  }

  /// Turns a relative upload path from the API into an absolute URL.
  static String? absoluteUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final origin = apiBaseUrl.replaceAll(RegExp(r'/api/v1/?$'), '');
    return '$origin${path.startsWith('/') ? '' : '/'}$path';
  }
}
