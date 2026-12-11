import 'package:flutter/foundation.dart';

enum AuthTransport { bearer, cookie }

/// Environment configuration. Endpoint paths live in [AppEndpoints].
abstract final class AppConfig {
  /// Chrome uses this PC. A real phone uses the PC's LAN address.
  /// Override via `--dart-define=API_BASE_URL=...` and optionally
  /// `--dart-define=AUTH_TRANSPORT=bearer|cookie`.
  static const String _apiBaseUrlOverride = String.fromEnvironment(
    'API_BASE_URL',
  );
  static const String _authTransportOverride = String.fromEnvironment(
    'AUTH_TRANSPORT',
  );

  /// Member API origin, including the `/api` suffix.
  /// Socket.IO derives its host by removing that suffix.
  static String get apiBaseUrl {
    if (_apiBaseUrlOverride.isNotEmpty) return _apiBaseUrlOverride;
    // Remote server
    return 'http://103.110.183.59/api';
    // Local:
    // if (kIsWeb) return 'http://localhost:3001/api';
    // return 'http://192.168.10.241:3001/api';
  }

  static AuthTransport get authTransport => authTransportFor(apiBaseUrl);

  static AuthTransport authTransportFor(String url) {
    switch (_authTransportOverride.toLowerCase()) {
      case 'bearer':
        return AuthTransport.bearer;
      case 'cookie':
        return AuthTransport.cookie;
      case '':
        final uri = Uri.tryParse(url);
        if (uri?.scheme.toLowerCase() == 'https') {
          return AuthTransport.cookie;
        }
        // HTTP (local or remote) uses Bearer — Cookie requires HTTPS.
        return AuthTransport.bearer;
      default:
        throw StateError('AUTH_TRANSPORT must be "bearer" or "cookie".');
    }
  }

  static bool isSafeAuthenticationUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return true;
    if (scheme != 'http') return false;
    // Local HTTP always OK; remote HTTP only with Bearer (no Cookie over cleartext).
    if (isLocalDevelopmentHost(uri.host)) return true;
    return authTransportFor(uri.toString()) == AuthTransport.bearer;
  }

  static bool isLocalDevelopmentHost(String host) {
    final normalized = host.toLowerCase();
    if (normalized == 'localhost' ||
        normalized.endsWith('.localhost') ||
        normalized == '::1' ||
        normalized.startsWith('127.')) {
      return true;
    }

    final octets = normalized.split('.').map(int.tryParse).toList();
    if (octets.length != 4 || octets.any((octet) => octet == null)) {
      return false;
    }
    final first = octets[0]!;
    final second = octets[1]!;
    return first == 10 ||
        (first == 192 && second == 168) ||
        (first == 172 && second >= 16 && second <= 31);
  }
}
