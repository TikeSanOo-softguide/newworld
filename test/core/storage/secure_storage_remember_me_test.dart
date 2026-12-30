import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/constants/app_constants.dart';
import 'package:newsworld/core/storage/secure_storage.dart';

void main() {
  late SecureStorage storage;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    storage = SecureStorage(const FlutterSecureStorage());
  });

  test(
    'remembered password uses a dedicated key and stays bound to the account',
    () async {
      await storage.writeRememberedPassword('secret', forAccount: 'member');

      expect(
        await storage.readRememberedPassword(forAccount: 'member') == 'secret',
        isTrue,
      );
      expect(await storage.readRememberedPassword(forAccount: 'other'), isNull);

      const plugin = FlutterSecureStorage();
      expect(
        await plugin.read(key: AppConstants.keyRememberedPassword),
        isNotNull,
      );
      expect(await plugin.read(key: AppConstants.keyAuthToken), isNull);
    },
  );

  test(
    'clearSession removes authentication data and keeps remembered password',
    () async {
      await storage.setAuthToken('member-jwt');
      await storage.setAccount('member');
      await storage.writeRememberedPassword('secret', forAccount: 'member');

      await storage.clearSession();

      expect(await storage.getAuthToken(), isNull);
      expect(await storage.getAccount(), isNull);
      expect(
        await storage.readRememberedPassword(forAccount: 'member') == 'secret',
        isTrue,
      );
    },
  );

  test('clearRememberedPassword removes only the remembered secret', () async {
    await storage.setAuthToken('member-jwt');
    await storage.writeRememberedPassword('secret', forAccount: 'member');

    await storage.clearRememberedPassword();

    expect(await storage.readRememberedPassword(), isNull);
    expect(await storage.getAuthToken(), 'member-jwt');
  });
}
