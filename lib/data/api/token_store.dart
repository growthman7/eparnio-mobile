import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Session tokens live in the platform's secure store (iOS Keychain, Android Keystore).
/// The password is never stored.
class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;
  String? _access, _refresh;

  String? get access => _access;
  String? get refresh => _refresh;
  bool get hasSession => _refresh != null;

  Future<void> load() async {
    _access = await _s.read(key: 'access');
    _refresh = await _s.read(key: 'refresh');
  }

  Future<void> save({required String access, String? refresh}) async {
    _access = access;
    await _s.write(key: 'access', value: access);
    if (refresh != null) {
      _refresh = refresh;
      await _s.write(key: 'refresh', value: refresh);
    }
  }

  Future<void> clear() async {
    _access = _refresh = null;
    await _s.delete(key: 'access');
    await _s.delete(key: 'refresh');
  }
}
