import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Claude API anahtarını işletim sisteminin güvenli deposunda tutar
/// (Mac/iPhone: Anahtar Zinciri, Windows: Kimlik Bilgileri Yöneticisi).
/// Veritabanına ya da repoya yazılmaz.
class ApiKeyStore {
  static const _key = 'anthropic_api_key';

  // Mac'te "Keychain Sharing" yetkisi ve imza profili gerektirmesin diye
  // eski tip anahtar zinciri kullanılır.
  static final _storage = Platform.isMacOS
      ? const FlutterSecureStorage(
          mOptions: MacOsOptions(usesDataProtectionKeychain: false),
        )
      : const FlutterSecureStorage();

  /// Kayıtlı anahtar; yoksa geliştirme için ANTHROPIC_API_KEY ortam değişkeni.
  static Future<String?> read() async {
    String? v;
    try {
      v = await _storage.read(key: _key);
    } on Exception {
      v = null; // depo açılamazsa ortam değişkenine düş
    }
    if (v != null && v.isNotEmpty) return v;
    final env = Platform.environment['ANTHROPIC_API_KEY'];
    return (env == null || env.isEmpty) ? null : env;
  }

  static Future<void> write(String value) => value.trim().isEmpty
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: value.trim());
}
