import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/crt_models.dart';

class SecureStorageService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _kPlatform = 'mt_platform';
  static const _kServer = 'mt_server';
  static const _kAccount = 'mt_account';
  static const _kPassword = 'mt_password';
  static const _kToken = 'metaapi_token';
  static const _kMetaAccountId = 'metaapi_account_id';

  Future<void> saveCredentials(BrokerCredentials creds) async {
    await _storage.write(key: _kPlatform, value: creds.platformString);
    await _storage.write(key: _kServer, value: creds.serverName);
    await _storage.write(key: _kAccount, value: creds.accountNumber);
    await _storage.write(key: _kPassword, value: creds.password);
    await _storage.write(key: _kToken, value: creds.metaApiToken);
    if (creds.metaApiAccountId != null) {
      await _storage.write(key: _kMetaAccountId, value: creds.metaApiAccountId);
    }
  }

  Future<BrokerCredentials?> loadCredentials() async {
    final platformStr = await _storage.read(key: _kPlatform);
    final server = await _storage.read(key: _kServer);
    final account = await _storage.read(key: _kAccount);
    final password = await _storage.read(key: _kPassword);
    final token = await _storage.read(key: _kToken);
    final metaId = await _storage.read(key: _kMetaAccountId);

    if (server == null || account == null || password == null || token == null) {
      return null;
    }

    return BrokerCredentials(
      platform: platformStr == 'mt4' ? PlatformType.mt4 : PlatformType.mt5,
      serverName: server,
      accountNumber: account,
      password: password,
      metaApiToken: token,
      metaApiAccountId: metaId,
    );
  }

  Future<void> clearCredentials() async {
    await _storage.deleteAll();
  }
}
