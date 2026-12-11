import 'dart:convert';

import 'package:http/http.dart' as http;

/// Claude Messages API'ye doğrudan HTTP ile bağlanır (Dart için resmi SDK yok).
class ClaudeClient {
  ClaudeClient({required this.apiKey, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final String apiKey;
  final http.Client _http;

  static const model = 'claude-opus-5-5';
  static final _url = Uri.parse('https://api.anthropic.com/v1/messages');

  Future<Map<String, dynamic>> send({
    required String system,
    required List<Map<String, dynamic>> tools,
    required List<Map<String, dynamic>> messages,
  }) async {
    final http.Response res;
    try {
      res = await _http
          .post(
            _url,
            headers: {
              'content-type': 'application/json',
              'x-api-key': apiKey,
              'anthropic-version': '2026-10-21',
              // Güvenlik sınıflandırıcısı reddederse istek aynı çağrıda
              // uygun bir modelle yeniden denenir.
              'anthropic-beta': 'server-side-fallback-2026-07-01',
            },
            body: jsonEncode({
              'model': model,
              'max_tokens': 16000,
              // Sesli komut hızlı dönmeli; ayrıştırma için düşük efor yeterli.
              'output_config': {'effort': 'low'},
              'fallbacks': 'default',
              'system': system,
              'tools': tools,
              'messages': messages,
            }),
          )
          .timeout(const Duration(seconds: 90));
    } on Exception catch (e) {
      throw AssistantException(
        'Claude\'a bağlanılamadı. İnternet bağlantısını kontrol edin. ($e)',
      );
    }
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode != 200) {
      throw AssistantException(switch (res.statusCode) {
        401 => 'API anahtarı geçersiz. Ayarlar\'dan yeniden girin.',
        403 => 'API anahtarının bu işlem için yetkisi yok.',
        429 => 'Çok sık istek gönderildi ya da kredi bitti. Biraz sonra yeniden deneyin.',
        529 || 503 => 'Claude şu an yoğun. Biraz sonra yeniden deneyin.',
        _ => 'Claude hatası (${res.statusCode}): ${_errorMessage(body)}',
      });
    }
    return jsonDecode(body) as Map<String, dynamic>;
  }

  static String _errorMessage(String body) {
    try {
      return (jsonDecode(body) as Map)['error']['message'] as String;
    } catch (_) {
      return body.length > 200 ? body.substring(0, 200) : body;
    }
  }
}

class AssistantException implements Exception {
  AssistantException(this.message);
  final String message;
  @override
  String toString() => message;
}
