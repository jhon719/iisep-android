import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Dónde se guarda el token entre una apertura de la app y la siguiente.
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class MemoryTokenStore implements TokenStore {
  String? _value;
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> write(String token) async => _value = token;
  @override
  Future<void> clear() async => _value = null;
}

/// Almacenamiento cifrado del teléfono. Si falla, la app sigue funcionando y
/// solo pide ingresar de nuevo la próxima vez.
class SecureTokenStore implements TokenStore {
  static const _key = 'iisep_token';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String token) async {
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {}
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}
