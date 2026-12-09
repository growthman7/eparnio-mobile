import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Session tokens live in the platform's secure store (iOS Keychain, Android Keystore).
/// Session tokens on web in RAM
/// The password is never stored.
class TokenStore {
  TokenStore([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;
  String? _access, _refresh;

  String? get access => _access;
  String? get refresh => _refresh;
  bool get hasSession => kIsWeb ? (_access != null || _refresh != null) : _refresh != null;

  Future<void> load() async {
    if(kIsWeb){
      return ;
    }
      _access = await _s.read(key: 'access');
      _refresh = await _s.read(key: 'refresh');
  }

  Future<void> save({required String access, String? refresh}) async {
    _access = access;
    if (refresh != null) {
      _refresh = refresh;
    }

    //Si on est sur mobile uniquement, on écrit sur le disque, sinon on garde en mémoire uniquement (web)
    if(!kIsWeb){
      await _s.write(key: 'access', value: access);
      if (refresh != null) {
        await _s.write(key: 'refresh', value: refresh);
      }
    }
  }

  Future<void> clear() async {
    //On vide la RAM partout
    _access = _refresh = null;

    //On vide le stockage sécurisé uniquement sur mobile, sur web on ne fait rien car on ne stocke rien sur le disque
    if(!kIsWeb){
      await _s.delete(key: 'access');
      await _s.delete(key: 'refresh');
    }
  }
}
