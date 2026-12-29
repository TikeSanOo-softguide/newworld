import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cookie_jar/cookie_jar.dart';

import '../constants/app_constants.dart';

final flutterSecureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

final secureStorageProvider = Provider<SecureStorage>((ref) {
  return SecureStorage(ref.watch(flutterSecureStorageProvider));
});

final memberCookieJarProvider = Provider<PersistCookieJar>((ref) {
  return PersistCookieJar(
    persistSession: false,
    storage: _SecureCookieStorage(ref.watch(flutterSecureStorageProvider)),
  );
});

/// Token and member session values in secure storage.
class SecureStorage {
  SecureStorage(this._storage);

  final FlutterSecureStorage _storage;

  Future<String?> getAuthToken() =>
      _storage.read(key: AppConstants.keyAuthToken);

  Future<void> setAuthToken(String? token) =>
      _write(AppConstants.keyAuthToken, token);

  Future<String?> getAuthOrigin() =>
      _storage.read(key: AppConstants.keyAuthOrigin);

  Future<void> setAuthOrigin(String? origin) =>
      _write(AppConstants.keyAuthOrigin, origin);

  Future<String?> getUserId() => _storage.read(key: AppConstants.keyAuthUserId);

  Future<void> setUserId(String? userId) =>
      _write(AppConstants.keyAuthUserId, userId);

  Future<String?> getCsrfToken() =>
      _storage.read(key: AppConstants.keyCsrfToken);

  Future<void> setCsrfToken(String? token) =>
      _write(AppConstants.keyCsrfToken, token);

  Future<String?> getAccount() => _storage.read(key: AppConstants.keyAccount);

  Future<void> setAccount(String? account) =>
      _write(AppConstants.keyAccount, account);

  Future<String?> getDisplayName() =>
      _storage.read(key: AppConstants.keyDisplayName);

  Future<void> setDisplayName(String? name) =>
      _write(AppConstants.keyDisplayName, name);

  Future<bool> getOldUserFlag() async {
    final value = await _storage.read(key: AppConstants.keyOldUserFlg);
    return value != 'false';
  }

  Future<void> setOldUserFlag(bool value) =>
      _write(AppConstants.keyOldUserFlg, value ? 'true' : 'false');

  Future<bool> getTrialUser() async {
    final value = await _storage.read(key: AppConstants.keyTrialUser);
    return value == 'true';
  }

  Future<void> setTrialUser(bool value) =>
      _write(AppConstants.keyTrialUser, value ? 'true' : 'false');

  Future<String> getBalance() async =>
      await _storage.read(key: AppConstants.keyBalance) ?? '0';

  Future<void> setBalance(String? balance) =>
      _write(AppConstants.keyBalance, balance);

  /// Remembered login password, bound to the account that saved it.
  /// Session cleanup must not call this.
  Future<String?> readRememberedPassword({String? forAccount}) async {
    final raw = await _storage.read(key: AppConstants.keyRememberedPassword);
    if (raw == null || raw.isEmpty) return null;

    final decoded = _decodeRememberedPassword(raw);
    if (decoded == null) return null;

    if (forAccount != null) {
      final expected = forAccount.trim();
      if (expected.isEmpty || decoded.account != expected) {
        return null;
      }
    }
    return decoded.password;
  }

  Future<void> writeRememberedPassword(
    String password, {
    required String forAccount,
  }) async {
    final account = forAccount.trim();
    if (password.isEmpty || account.isEmpty) {
      await clearRememberedPassword();
      return;
    }
    await _storage.write(
      key: AppConstants.keyRememberedPassword,
      value: jsonEncode({'account': account, 'password': password}),
    );
  }

  Future<void> clearRememberedPassword() {
    return _storage.delete(key: AppConstants.keyRememberedPassword);
  }

  Future<void> clearSession() async {
    await Future.wait([
      _storage.delete(key: AppConstants.keyAuthToken),
      _storage.delete(key: AppConstants.keyAuthOrigin),
      _storage.delete(key: AppConstants.keyAuthUserId),
      _storage.delete(key: AppConstants.keyCsrfToken),
      _storage.delete(key: AppConstants.keyAccount),
      _storage.delete(key: AppConstants.keyDisplayName),
      _storage.delete(key: AppConstants.keyOldUserFlg),
      _storage.delete(key: AppConstants.keyTrialUser),
      _storage.delete(key: AppConstants.keyBalance),
    ]);
  }

  ({String account, String password})? _decodeRememberedPassword(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final account = decoded['account']?.toString().trim() ?? '';
      final password = decoded['password']?.toString() ?? '';
      if (account.isEmpty || password.isEmpty) return null;
      return (account: account, password: password);
    } on FormatException {
      return null;
    }
  }

  Future<void> _write(String key, String? value) async {
    if (value == null || value.isEmpty) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: value);
    }
  }
}

class _SecureCookieStorage extends Storage {
  const _SecureCookieStorage(this._storage);

  static const _prefix = 'member_cookie_jar_';

  final FlutterSecureStorage _storage;

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {}

  @override
  Future<String?> read(String key) => _storage.read(key: '$_prefix$key');

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: '$_prefix$key', value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: '$_prefix$key');

  @override
  Future<void> deleteAll(List<String> keys) async {
    await Future.wait(keys.map(delete));
  }
}
