/// Veli portalının Supabase'inden veriyi doğrudan okur ("Portaldan eşitle").
///
/// Merve portala hangi e-posta ve şifreyle giriyorsa onunla oturum açılır;
/// portalın RLS kuralları bu hesaba (rolü `owner`) yalnızca kendi kliniğini
/// gösterir. Uygulamada servis anahtarı yoktur ve portala hiçbir şey yazılmaz:
/// yalnızca `select` istekleri gider.
///
/// Şifre saklanmaz. Girişte dönen yenileme belirteci cihazın güvenli
/// deposunda tutulur; Supabase her yenilemede yenisini verir.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'portal_import.dart';

/// Portalın adresi ve herkese açık (publishable) anahtarı. Bu anahtar portal
/// sitesinin kendisinde de açıktır; tek başına hiçbir veriyi göstermez, veriyi
/// RLS ve Merve'nin girişi açar.
const portalUrl = 'https://fyipfppnqtjgnstxfoer.supabase.co';
const portalKey = 'sb_publishable_QQvHyjAUpxSz2Oz4282GBA_dOiIjSZj';

/// Ekrana olduğu gibi gösterilecek Türkçe hata.
class PortalError implements Exception {
  const PortalError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Oturum bilgisinin saklandığı yer; testte bellek içi olanı kullanılır.
abstract class PortalSessionStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

/// Mac/iPhone: Anahtar Zinciri, Windows: Kimlik Bilgileri Yöneticisi.
class SecurePortalSessionStore implements PortalSessionStore {
  // ApiKeyStore ile aynı nedenle Mac'te eski tip anahtar zinciri.
  static final _storage = Platform.isMacOS
      ? const FlutterSecureStorage(
          mOptions: MacOsOptions(usesDataProtectionKeychain: false),
        )
      : const FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } on Exception {
      return null;
    }
  }

  @override
  Future<void> write(String key, String? value) => value == null
      ? _storage.delete(key: key)
      : _storage.write(key: key, value: value);
}

class PortalClient {
  PortalClient({http.Client? client, PortalSessionStore? store})
    : _http = client ?? http.Client(),
      _store = store ?? SecurePortalSessionStore();

  final http.Client _http;
  final PortalSessionStore _store;

  static const _refreshKey = 'portal_refresh_token';
  static const _emailKey = 'portal_email';

  /// PostgREST bir istekte en çok bu kadar satır verir.
  static const pageSize = 1000;

  /// Giriş yapılmışsa e-posta, yapılmamışsa null.
  Future<String?> signedInEmail() async =>
      await _store.read(_refreshKey) == null ? null : _store.read(_emailKey);

  Future<void> signIn(String email, String password) async {
    final session = await _token('password', {
      'email': email.trim(),
      'password': password,
    });
    await _store.write(_emailKey, email.trim());
    await _ensureOwner(session);
  }

  Future<void> signOut() async {
    await _store.write(_refreshKey, null);
    await _store.write(_emailKey, null);
  }

  /// Portaldaki her şeyi tools/portal_export.sql'in verdiği biçimde indirir.
  Future<PortalExport> download() async {
    final refresh = await _store.read(_refreshKey);
    if (refresh == null) throw const PortalError('Önce portala giriş yap.');
    final session = await _token('refresh_token', {'refresh_token': refresh});
    await _ensureOwner(session);
    final token = session['access_token'] as String;

    Future<List<Json>> get(String table, String select, String order) =>
        _getAll(token, table, select, order);

    final guardians = await get(
      'guardians',
      'child_id,relation,profiles(full_name,phone)',
      'child_id,profile_id',
    );
    final sessions = await get(
      'sessions',
      'id,child_id,scheduled_at,status,activities_done,therapist_note,'
          'fee_amount,session_private_notes(note)',
      'scheduled_at,id',
    );
    return PortalExport.fromJson({
      'format': 'veli-portal-export',
      'version': 1,
      'children': await get(
        'children',
        'id,first_name,last_name,birth_date,status,diagnosis_tags,'
            'started_at,default_fee,created_at',
        'created_at,id',
      ),
      'guardians': [
        for (final g in guardians)
          {
            'child_id': g['child_id'],
            'relation': g['relation'],
            'full_name': (g['profiles'] as Map?)?['full_name'],
            'phone': (g['profiles'] as Map?)?['phone'],
          },
      ],
      'child_health': await get(
        'child_health',
        'child_id,medical_history,allergies,medications,referring_md,'
            'assessment_summary',
        'child_id',
      ),
      'sessions': [
        for (final s in sessions)
          {
            for (final MapEntry(:key, :value) in s.entries)
              if (key != 'session_private_notes') key: value,
            'private_note': _note(s),
          },
      ],
      'payments': await get(
        'payments',
        'id,child_id,amount,method,paid_at,note',
        'paid_at,id',
      ),
      'balances': await get(
        'child_balances',
        'child_id,total_fee,total_paid',
        'child_id',
      ),
    });
  }

  /// Bire bir ilişki PostgREST sürümüne göre nesne ya da dizi gelebilir.
  static String? _note(Json s) {
    final n = s['session_private_notes'];
    final row = n is List ? (n.isEmpty ? null : n.first) : n;
    return (row as Map?)?['note'] as String?;
  }

  Future<Json> _token(String grant, Json body) async {
    final res = await _send(
      () => _http.post(
        Uri.parse('$portalUrl/auth/v1/token?grant_type=$grant'),
        headers: {'apikey': portalKey, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
    );
    if (res.statusCode >= 500) {
      throw const PortalError('Portal şu an yanıt vermiyor, sonra dene.');
    }
    if (res.statusCode != 200) {
      if (grant == 'password') {
        throw const PortalError('E-posta ya da şifre yanlış.');
      }
      await signOut();
      throw const PortalError(
        'Portal oturumunun süresi dolmuş. Ayarlar\'dan yeniden giriş yap.',
      );
    }
    final session = jsonDecode(utf8.decode(res.bodyBytes)) as Json;
    await _store.write(_refreshKey, session['refresh_token'] as String);
    return session;
  }

  /// Veli hesabıyla girilirse RLS yalnızca o velinin çocuğunu gösterir ve
  /// eşitleme diğer herkesi siler sanır; bu yüzden rol baştan denetlenir.
  Future<void> _ensureOwner(Json session) async {
    final id = (session['user'] as Map)['id'];
    final rows = await _getAll(
      session['access_token'] as String,
      'profiles',
      'role',
      'id',
      filter: 'id=eq.$id',
    );
    if (rows.isEmpty || rows.first['role'] != 'owner') {
      await signOut();
      throw const PortalError(
        'Bu hesap klinik hesabı değil. Merve\'nin portal hesabıyla gir.',
      );
    }
  }

  Future<List<Json>> _getAll(
    String token,
    String table,
    String select,
    String order, {
    String? filter,
  }) async {
    final all = <Json>[];
    while (true) {
      final uri = Uri.parse(
        '$portalUrl/rest/v1/$table?select=$select&order=$order'
        '&limit=$pageSize&offset=${all.length}'
        '${filter == null ? '' : '&$filter'}',
      );
      final res = await _send(
        () => _http.get(
          uri,
          headers: {'apikey': portalKey, 'Authorization': 'Bearer $token'},
        ),
      );
      if (res.statusCode != 200) {
        throw PortalError(
          'Portal "$table" için hata verdi (${res.statusCode}).',
        );
      }
      final page = (jsonDecode(utf8.decode(res.bodyBytes)) as List)
          .cast<Json>();
      all.addAll(page);
      if (page.length < pageSize) return all;
    }
  }

  Future<http.Response> _send(Future<http.Response> Function() f) async {
    try {
      return await f().timeout(const Duration(seconds: 30));
    } on PortalError {
      rethrow;
    } on Exception {
      throw const PortalError(
        'Portala ulaşılamadı. İnternet bağlantısını kontrol et.',
      );
    }
  }
}
