/// Yapay zekâya kimlik gitmemesi için cümledeki isimleri koda çevirir,
/// yanıttaki kodları cihazda isme geri çevirir.
///
/// * Kayıtlı çocuğun adı (ya da yalnızca bir çocuğa ait olan ad parçası,
///   ör. "Ali") → çocuğun kodu (C-001).
/// * Kayıtlı olmayan, büyük harfle başlayan kelimeler (yeni bir çocuğun adı
///   olabilir) → KISI-1, KISI-2 ... Bunlar yalnızca bu cihazda çözülür.
library;

class ChildAlias {
  ChildAlias({required this.id, required this.code, required this.fullName});
  final String id;
  final String code;
  final String fullName;
}

class Pseudonymizer {
  Pseudonymizer(List<ChildAlias> children) {
    // Bir ad parçası birden fazla çocukta geçiyorsa (ör. ortak soyad)
    // o parça tek başına eşleştirilmez.
    final partOwners = <String, Set<String>>{};
    for (final c in children) {
      _codeToName[c.code] = c.fullName;
      _codeToId[c.code] = c.id;
      _aliases[_norm(c.fullName)] = c.code;
      for (final part in c.fullName.split(RegExp(r'\s+'))) {
        if (part.length < 2) continue;
        (partOwners[_norm(part)] ??= {}).add(c.code);
      }
    }
    partOwners.forEach((part, owners) {
      if (owners.length == 1) _aliases.putIfAbsent(part, () => owners.first);
    });
  }

  final _aliases = <String, String>{}; // normalize edilmiş ad → kod
  final _codeToName = <String, String>{};
  final _codeToId = <String, String>{};
  final _placeholders = <String, String>{}; // KISI-n → asıl kelime
  final _placeholderOf = <String, String>{}; // normalize kelime → KISI-n

  String? childIdForCode(String code) => _codeToId[code];
  String? nameForCode(String code) => _codeToName[code];

  /// KISI-n'in temsil ettiği asıl ad (yeni çocuk kaydı için).
  String? placeholderName(String token) => _placeholders[token];

  /// Cümle başı olsa da isim sayılmayan, büyük harfle yazılabilen kelimeler.
  static const _commonWords = {
    'aile',
    'ailesi',
    'annesi',
    'babası',
    'veli',
    'bugün',
    'yarın',
    'dün',
    'bu',
    'şu',
    'o',
    'bir',
    've',
    'ile',
    'için',
    'son',
    'yeni',
    'lütfen',
    'pazartesi',
    'salı',
    'çarşamba',
    'perşembe',
    'cuma',
    'cumartesi',
    'pazar',
    'ocak',
    'şubat',
    'mart',
    'nisan',
    'mayıs',
    'haziran',
    'temmuz',
    'ağustos',
    'eylül',
    'ekim',
    'kasım',
    'aralık',
    'haftaya',
    'gelecek',
    'geçen',
    'randevu',
    'randevusu',
    'seans',
    'seansı',
    'ödeme',
    'nakit',
    'iban',
    'kart',
    'havale',
    'paket',
    'paketi',
    'rapor',
    'raporu',
    'raporunu',
    'göster',
    'oluştur',
    'ekle',
    'sil',
    'iptal',
    'kaydet',
    'merve',
    'kvkk',
    'spm',
    'spm-p',
    'tamam',
    'evet',
    'hayır',
    'saat',
    'kız',
    'erkek',
    'onu',
    'onun',
    'bana',
    'benim',
    'hepsini',
    'şimdi',
    'akşam',
    'sabah',
    'öğle',
    'öğleden',
    'sonra',
    'önce',
    'ay',
    'hafta',
    'gün',
    'lira',
    'tl',
  };

  static String _norm(String s) =>
      s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase().trim();

  // Harf dizisi; arkasından gelen kesme işaretli ek ayrı tutulur (Ali'nin).
  static final _word = RegExp(r"[A-Za-zÇĞİÖŞÜçğıöşü]+");

  /// Merve'nin cümlesini yapay zekâya gidecek hale getirir.
  String hide(String text) {
    var out = text;
    // Önce çok kelimeli tam adlar (uzundan kısaya).
    final full = _aliases.keys.where((k) => k.contains(' ')).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final name in full) {
      out = out.replaceAllMapped(
        RegExp(
          r'(?<![\p{L}])' + RegExp.escape(name) + r'(?![\p{L}])',
          caseSensitive: false,
          unicode: true,
        ),
        (_) => _aliases[name]!,
      );
    }
    final buf = StringBuffer();
    var last = 0;
    for (final m in _word.allMatches(out)) {
      buf.write(out.substring(last, m.start));
      buf.write(_hideWord(m.group(0)!, out, m.start));
      last = m.end;
    }
    buf.write(out.substring(last));
    return buf.toString();
  }

  String _hideWord(String word, String text, int start) {
    // Zaten bir kodun parçası (C-001, KISI-1) ise dokunma.
    if (start >= 2 && text.substring(start - 2, start) == 'C-') return word;
    if (word == 'C' || word == 'KISI') return word;
    final n = _norm(word);
    final code = _aliases[n];
    if (code != null) return code;
    final capital = word[0] != word[0].toLowerCase();
    if (!capital || _commonWords.contains(n) || word.length < 2) return word;
    return _placeholderOf.putIfAbsent(n, () {
      final token = 'KISI-${_placeholders.length + 1}';
      _placeholders[token] = word;
      return token;
    });
  }

  static final _token = RegExp(r'\b(C-\d{3,}|KISI-\d+)\b');

  /// Yapay zekânın yanıtındaki kodları cihazda isme çevirir.
  String reveal(String text) => text.replaceAllMapped(_token, (m) {
    final t = m.group(1)!;
    return _codeToName[t] ?? _placeholders[t] ?? t;
  });
}
