import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:intl/intl.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'claude_client.dart';

/// Merve'nin onayını bekleyen tek bir değişiklik.
class PendingChange {
  PendingChange(this.description, this._apply);

  /// Merve'nin gördüğü cümle (isimler cihazda yerleştirilmiş).
  final String description;

  /// Çakışma gibi dikkat edilmesi gereken bir durum varsa.
  String? warning;
  final Future<void> Function(_ApplyContext ctx) _apply;
}

class _ApplyContext {
  _ApplyContext(this.db);
  final AppDatabase db;

  /// Bu onayda yeni açılan çocuklar: ad → çocuk id.
  final created = <String, String>{};
}

class AssistantResult {
  AssistantResult({
    required this.reply,
    required this.changes,
    required this.openChildIds,
  });

  /// Claude'un Merve'ye cevabı (isimler yerleştirilmiş).
  final String reply;
  final List<PendingChange> changes;

  /// "Kartını aç" düğmesi gösterilecek çocuklar.
  final List<String> openChildIds;
}

/// Onaylanan değişiklikleri sırayla uygular. Biri hata verirse durur ve
/// uygulanabilenlerin sayısını döner.
Future<int> applyChanges(AppDatabase db, List<PendingChange> changes) async {
  final ctx = _ApplyContext(db);
  var done = 0;
  for (final c in changes) {
    await c._apply(ctx);
    done++;
  }
  return done;
}

/// Bir sesli/yazılı komutu Claude ile değişiklik listesine çevirir.
///
/// Claude veriyi değiştiremez: yazma araçları yalnızca [PendingChange]
/// üretir. Okuma araçları (randevu listesi, çocuk özeti) hemen çalışır.
class Assistant {
  Assistant(this.db, this.client, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase db;
  final ClaudeClient client;
  final DateTime Function() _now;

  static const _maxRounds = 8;

  Future<AssistantResult> run(String command) async {
    final kids = await db.select(db.children).get();
    final session = _Session(db, kids, _now());

    final messages = <Map<String, dynamic>>[
      {
        'role': 'user',
        'content': '${session.context()}\n\nMerve\'nin komutu:\n$command',
      },
    ];
    String reply = '';
    for (var round = 0; round < _maxRounds; round++) {
      final res = await client.send(
        system: systemPrompt,
        tools: toolDefinitions,
        messages: messages,
      );
      final content = (res['content'] as List).cast<Map<String, dynamic>>();
      final stop = res['stop_reason'];
      if (stop == 'refusal') {
        throw AssistantException(
          'Claude bu isteği yanıtlamadı. Cümleyi farklı söyleyerek yeniden deneyin.',
        );
      }
      final texts = content
          .where((b) => b['type'] == 'text')
          .map((b) => b['text'] as String)
          .join('\n')
          .trim();
      if (texts.isNotEmpty) reply = texts;
      final uses = content.where((b) => b['type'] == 'tool_use').toList();
      if (stop != 'tool_use' || uses.isEmpty) break;

      // Yanıtın tamamı (düşünme blokları dahil) aynen geri gönderilir.
      messages.add({'role': 'assistant', 'content': content});
      final results = <Map<String, dynamic>>[];
      for (final u in uses) {
        String out;
        var isError = false;
        try {
          out = await session.handle(
            u['name'] as String,
            (u['input'] as Map).cast<String, dynamic>(),
          );
        } on _ToolError catch (e) {
          out = e.message;
          isError = true;
        }
        results.add({
          'type': 'tool_result',
          'tool_use_id': u['id'],
          'content': out,
          if (isError) 'is_error': true,
        });
      }
      messages.add({'role': 'user', 'content': results});
    }
    return AssistantResult(
      reply: reply,
      changes: session.changes,
      openChildIds: session.openChildIds,
    );
  }

  static const systemPrompt = '''
Sen Ergoterapist Merve'nin asistanısın. Merve sesli ya da yazılı kısa komutlar verir; sen bunları araç çağrılarına çevirirsin.

Kurallar:
- Çocukları araçlara kayıtlı çocuklar listesinde yazdığı gibi, tam adıyla ver. Merve yalnızca ilk adı söylerse listedeki eşleşen çocuğu kullan; birden fazla eşleşme varsa hangisi olduğunu sor. Listede olmayan bir ad yeni bir çocuksa önce create_child ile kayıt aç, sonra aynı adı çocuk olarak kullan.
- Yazma araçları hiçbir şeyi hemen değiştirmez; Merve'nin onay listesine ekler. Bu yüzden "yapayım mı" diye sorma; komuttaki her işi doğrudan araçla öner.
- Var olan bir randevuyu taşımak, iptal etmek ya da durumunu değiştirmek için önce list_appointments ile randevu kodunu (R1 gibi) bul.
- Tarihler Türkiye saatiyle. "Yarın", "perşembe", "haftaya salı" gibi ifadeleri verilen bugünün tarihine göre çöz. Saat söylenmediyse ve gerekliyse tahmin etme, eksik olduğunu söyle.
- Ödeme yöntemi söylenmediyse nakit varsayma; eksik olduğunu belirt ve o ödemeyi önerme.
- "Raporunu göster", "durumu ne" gibi isteklerde child_summary ile bilgiyi al, kısaca özetle ve open_child ile kartını aç.
- Komut anlaşılmıyorsa ya da araçlarla yapılamıyorsa hiçbir araç çağırma, nedenini tek cümleyle söyle.
- Son cevabın Merve'ye kısa bir Türkçe özet olsun: ne önerdiğini ya da neyi yapamadığını 1-3 cümleyle söyle. Çocuklardan adlarıyla söz et.''';

  static final toolDefinitions = <Map<String, dynamic>>[
    _tool(
      'list_appointments',
      'Tarih aralığındaki randevuları listeler. Her randevunun kodu (R1...), çocuğu, zamanı, türü ve durumu döner. Bir randevuyu değiştirmeden önce kodunu bulmak için kullan.',
      {
        'from': _str('Başlangıç tarihi, YYYY-MM-DD'),
        'to': _str('Bitiş tarihi (dahil), YYYY-MM-DD'),
        'child': _str('İsteğe bağlı çocuk adı; tümü için boş bırak'),
      },
      required: ['from', 'to'],
    ),
    _tool(
      'child_summary',
      'Bir çocuğun özeti: durum, bakiye, paketteki kalan seans, eksik belgeler, son seansların notları ve gelecek randevular.',
      {'child': _str('Çocuğun adı')},
      required: ['child'],
    ),
    _tool(
      'open_child',
      'Merve\'nin ekranında çocuğun kartını açan bir düğme ekler.',
      {'child': _str('Çocuğun adı')},
      required: ['child'],
    ),
    _tool(
      'create_child',
      'Yeni çocuk kaydı önerir.',
      {
        'name': _str('Çocuğun adı soyadı'),
        'status': _enum(['aday', 'aktif'], 'Varsayılan aday'),
        'guardian_phone': _str('Veli telefonu, biliniyorsa'),
      },
      required: ['name'],
    ),
    _tool(
      'create_appointment',
      'Yeni randevu önerir.',
      {
        'child': _str(
          'Çocuğun adı; yeni çocuk için create_child\'a verilen ad',
        ),
        'kind': _enum(
          AppointmentKind.values.map((e) => e.name).toList(),
          'seans (40 dk), degerlendirme (60 dk), gorusme (aile görüşmesi, 30 dk)',
        ),
        'start': _str('Başlangıç, YYYY-MM-DDTHH:MM (Türkiye saati)'),
        'duration_min': {
          'type': 'integer',
          'description':
              'Dakika; söylenmediyse gönderme, türün varsayılanı kullanılır',
        },
      },
      required: ['child', 'kind', 'start'],
    ),
    _tool(
      'move_appointment',
      'Var olan randevuyu yeni zamana taşımayı önerir.',
      {
        'appointment': _str('Randevu kodu (R1 gibi)'),
        'start': _str('Yeni başlangıç, YYYY-MM-DDTHH:MM'),
      },
      required: ['appointment', 'start'],
    ),
    _tool(
      'set_appointment_status',
      'Randevu durumunu değiştirmeyi önerir: yapildi (seans yapıldı, paketten düşer ya da ücret yazılır), gelmedi, iptal, planlandi.',
      {
        'appointment': _str('Randevu kodu'),
        'status': _enum(
          AppointmentStatus.values.map((e) => e.name).toList(),
          '',
        ),
      },
      required: ['appointment', 'status'],
    ),
    _tool(
      'delete_appointment',
      'Yanlış girilmiş randevuyu silmeyi önerir. Gelmeyen ya da vazgeçilen randevu için silme değil set_appointment_status kullan.',
      {'appointment': _str('Randevu kodu')},
      required: ['appointment'],
    ),
    _tool(
      'record_payment',
      'Aileden alınan ödemeyi kaydetmeyi önerir.',
      {
        'child': _str('Çocuğun adı'),
        'amount': {'type': 'integer', 'description': 'Tutar, TL, kuruşsuz'},
        'method': _enum(
          PaymentMethod.values.map((e) => e.name).toList(),
          'nakit, iban (havale/EFT), kart',
        ),
        'timing': _enum(
          PaymentTiming.values.map((e) => e.name).toList(),
          'seansta (o günkü seans için), haftalik, pesin (paket için peşin). Söylenmediyse seansta',
        ),
        'date': _str('Ödeme tarihi YYYY-MM-DD; söylenmediyse bugün'),
      },
      required: ['child', 'amount', 'method'],
    ),
    _tool(
      'sell_package',
      'Aileye paket satışını önerir (güncel fiyattan).',
      {
        'child': _str('Çocuğun adı'),
        'package': _enum([
          'baslangicPaketi',
          'onluProgram',
        ], 'baslangicPaketi: danışmanlık + 3 seans; onluProgram: 10 seans'),
      },
      required: ['child', 'package'],
    ),
    _tool(
      'set_document_status',
      'Bir belgenin durumunu değiştirmeyi önerir.',
      {
        'child': _str('Çocuğun adı'),
        'document': _enum(
          DocumentKind.values.map((e) => e.name).toList(),
          DocumentKind.values.map((e) => '${e.name}: ${e.label}').join('; '),
        ),
        'status': _enum(DocumentStatus.values.map((e) => e.name).toList(), ''),
      },
      required: ['child', 'document', 'status'],
    ),
  ];

  static Map<String, dynamic> _tool(
    String name,
    String description,
    Map<String, dynamic> props, {
    required List<String> required,
  }) => {
    'name': name,
    'description': description,
    'input_schema': {
      'type': 'object',
      'properties': props,
      'required': required,
      'additionalProperties': false,
    },
  };

  static Map<String, dynamic> _str(String d) => {
    'type': 'string',
    'description': d,
  };
  static Map<String, dynamic> _enum(List<String> values, String d) => {
    'type': 'string',
    'enum': values,
    if (d.isNotEmpty) 'description': d,
  };
}

class _ToolError implements Exception {
  _ToolError(this.message);
  final String message;
}

/// Tek bir komutun araç çağrılarını yürütür.
class _Session {
  _Session(this.db, this.kids, this.now) {
    // Aynı adlı iki çocuk olursa ikincisi "Ad (2)" diye ayrılır.
    for (final k in kids) {
      var ref = k.fullName;
      for (var n = 2; _refs.containsKey(ref); n++) {
        ref = '${k.fullName} ($n)';
      }
      _refs[ref] = k.id;
    }
  }
  final AppDatabase db;
  final List<ChildrenData> kids;
  final DateTime now;

  /// Claude'a verilen çocuk adı → çocuk id.
  final _refs = <String, String>{};

  final changes = <PendingChange>[];
  final openChildIds = <String>[];
  final _apptRefs = <String, String>{}; // R1 → randevu id
  final _newChildren = <String>{}; // bu komutta önerilen yeni çocuklar

  static final _day = DateFormat('d MMMM EEEE', 'tr_TR');
  static final _hm = DateFormat('HH:mm', 'tr_TR');
  static final _iso = DateFormat('yyyy-MM-dd');

  String context() {
    final roster = kids.isEmpty
        ? '(kayıtlı çocuk yok)'
        : [
            for (final e in _refs.entries)
              '${e.key}: ${_ageRange(kids.firstWhere((k) => k.id == e.value).birthDate)}, '
                  '${kids.firstWhere((k) => k.id == e.value).status.label}',
          ].join('\n');
    return 'Bugün: ${_iso.format(now)} ${DateFormat('EEEE HH:mm', 'tr_TR').format(now)}\n'
        'Kayıtlı çocuklar:\n$roster';
  }

  String _ageRange(DateTime? b) {
    if (b == null) return 'yaş bilinmiyor';
    var y = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) y--;
    return '$y-${y + 1} yaş';
  }

  // ------------------------------------------------------------ çözümleme

  String? _idOf(String ref) =>
      _refs[ref] ??
      _refs.entries
          .where((e) => e.key.toLowerCase() == ref.toLowerCase())
          .firstOrNull
          ?.value;

  /// Onay listesinde gösterilen ad (yazım farkı varsa kayıttaki ad).
  String _name(String ref) {
    final id = _idOf(ref);
    return id == null ? ref : kids.firstWhere((k) => k.id == id).fullName;
  }

  /// Var olan çocuk için id; yeni (bu komutta önerilen) çocuk için null.
  String? _child(Object? ref, {bool allowNew = true}) {
    final r = (ref as String?)?.trim() ?? '';
    final id = _idOf(r);
    if (id != null) return id;
    if (allowNew && _newChildren.contains(r)) return null;
    throw _ToolError(
      '"$r" kayıtlı çocuklar listesinde yok. Yeni çocuksa önce create_child çağır.',
    );
  }

  Future<String> _resolveChild(_ApplyContext ctx, String ref) async {
    final id = _idOf(ref) ?? ctx.created[ref];
    if (id == null) throw StateError('$ref çözülemedi');
    return id;
  }

  String _appt(Object? ref) {
    final id = _apptRefs[(ref as String?)?.trim()];
    if (id == null) {
      throw _ToolError(
        'Randevu kodu bilinmiyor: "$ref". Önce list_appointments çağır.',
      );
    }
    return id;
  }

  DateTime _dateTime(Object? s) {
    final v = (s as String?)?.trim() ?? '';
    final d = DateTime.tryParse(v.length == 16 ? '$v:00' : v);
    if (d == null) {
      throw _ToolError('Zaman YYYY-MM-DDTHH:MM biçiminde olmalı: "$v"');
    }
    return DateTime(d.year, d.month, d.day, d.hour, d.minute);
  }

  DateTime _date(Object? s) {
    final d = DateTime.tryParse((s as String?)?.trim() ?? '');
    if (d == null) throw _ToolError('Tarih YYYY-MM-DD biçiminde olmalı: "$s"');
    return DateTime(d.year, d.month, d.day);
  }

  T _enumOf<T extends Enum>(List<T> values, Object? name, String what) =>
      values.where((v) => v.name == name).firstOrNull ??
      (throw _ToolError('Geçersiz $what: "$name"'));

  String _when(DateTime t) => '${_day.format(t)} ${_hm.format(t)}';

  PendingChange _propose(
    String description,
    Future<void> Function(_ApplyContext) apply,
  ) {
    final c = PendingChange(description, apply);
    changes.add(c);
    return c;
  }

  String _queued(PendingChange c) =>
      'Onay listesine eklendi (#${changes.length})${c.warning == null ? '' : '. Uyarı: ${c.warning}'}';

  // ---------------------------------------------------------------- araçlar

  Future<String> handle(String name, Map<String, dynamic> i) async {
    switch (name) {
      case 'list_appointments':
        return _listAppointments(i);
      case 'child_summary':
        return _summary(i);
      case 'open_child':
        final id = _child(i['child'], allowNew: false)!;
        if (!openChildIds.contains(id)) openChildIds.add(id);
        return 'Düğme eklendi.';

      case 'create_child':
        final token = (i['name'] as String?)?.trim() ?? '';
        if (token.isEmpty) throw _ToolError('Ad boş olamaz.');
        if (_idOf(token) != null) {
          throw _ToolError(
            '"$token" zaten kayıtlı. Kayıtlı çocuk için yeni kayıt açma.',
          );
        }
        final status = i['status'] == 'aktif'
            ? ChildStatus.aktif
            : ChildStatus.aday;
        final phone = (i['guardian_phone'] as String?)?.trim() ?? '';
        _newChildren.add(token);
        return _queued(
          _propose(
            'Yeni çocuk kaydı: $token (${status.label})${phone.isEmpty ? '' : ', veli tel. $phone'}',
            (ctx) async => ctx.created[token] = await ctx.db.addChild(
              fullName: token,
              status: status,
              guardianPhone: phone,
            ),
          ),
        );

      case 'create_appointment':
        final ref = (i['child'] as String).trim();
        _child(ref);
        final kind = _enumOf(AppointmentKind.values, i['kind'], 'randevu türü');
        final start = _dateTime(i['start']);
        final dur = (i['duration_min'] as num?)?.toInt() ?? kind.defaultMinutes;
        if (dur < 10 || dur > 240) {
          throw _ToolError('Süre 10-240 dakika olmalı.');
        }
        final c = _propose(
          'Randevu: ${_name(ref)}, ${_when(start)}, ${kind.label} ($dur dk)',
          (ctx) async => ctx.db.addAppointment(
            childId: await _resolveChild(ctx, ref),
            kind: kind,
            startsAt: start,
            durationMin: dur,
          ),
        );
        c.warning = await _clash(start, dur);
        return _queued(c);

      case 'move_appointment':
        final id = _appt(i['appointment']);
        final start = _dateTime(i['start']);
        final a = await (db.select(
          db.appointments,
        )..where((x) => x.id.equals(id))).getSingle();
        final c = _propose(
          'Randevu taşı: ${await _apptLabel(a)} → ${_when(start)}',
          (ctx) => ctx.db.moveAppointment(id, start),
        );
        c.warning = await _clash(start, a.durationMin, ignoreId: id);
        return _queued(c);

      case 'set_appointment_status':
        final id = _appt(i['appointment']);
        final status = _enumOf(AppointmentStatus.values, i['status'], 'durum');
        final a = await (db.select(
          db.appointments,
        )..where((x) => x.id.equals(id))).getSingle();
        return _queued(
          _propose(
            'Randevu durumu: ${await _apptLabel(a)} → ${status.label}',
            (ctx) => ctx.db.setAppointmentStatus(id, status),
          ),
        );

      case 'delete_appointment':
        final id = _appt(i['appointment']);
        final a = await (db.select(
          db.appointments,
        )..where((x) => x.id.equals(id))).getSingle();
        return _queued(
          _propose(
            'Randevuyu sil: ${await _apptLabel(a)}',
            (ctx) => ctx.db.deleteAppointment(id),
          ),
        );

      case 'record_payment':
        final ref = (i['child'] as String).trim();
        _child(ref);
        final amount = (i['amount'] as num?)?.toInt() ?? 0;
        if (amount <= 0) throw _ToolError('Tutar pozitif olmalı.');
        final method = _enumOf(
          PaymentMethod.values,
          i['method'],
          'ödeme yöntemi',
        );
        final timing = i['timing'] == null || i['timing'] == ''
            ? PaymentTiming.seansta
            : _enumOf(PaymentTiming.values, i['timing'], 'ödeme zamanı');
        final date = i['date'] == null || i['date'] == ''
            ? now
            : _date(i['date']);
        return _queued(
          _propose(
            'Ödeme: ${_name(ref)}, ${NumberFormat.decimalPattern('tr_TR').format(amount)} ₺, '
            '${method.label}, ${timing.label}, ${_day.format(date)}',
            (ctx) async => ctx.db.addPayment(
              childId: await _resolveChild(ctx, ref),
              amount: amount,
              method: method,
              timing: timing,
              paidOn: date,
            ),
          ),
        );

      case 'sell_package':
        final ref = (i['child'] as String).trim();
        _child(ref);
        final kind = _enumOf(
          [PriceKind.baslangicPaketi, PriceKind.onluProgram],
          i['package'],
          'paket',
        );
        final price = await db.priceOf(kind);
        return _queued(
          _propose(
            'Paket: ${_name(ref)}, ${kind.label}, ${NumberFormat.decimalPattern('tr_TR').format(price)} ₺',
            (ctx) async =>
                ctx.db.sellPackage(await _resolveChild(ctx, ref), kind),
          ),
        );

      case 'set_document_status':
        final ref = (i['child'] as String).trim();
        _child(ref);
        final doc = _enumOf(DocumentKind.values, i['document'], 'belge');
        final status = _enumOf(
          DocumentStatus.values,
          i['status'],
          'belge durumu',
        );
        return _queued(
          _propose(
            'Belge: ${_name(ref)}, ${doc.label} → ${status.label}',
            (ctx) async => ctx.db.setDocumentStatus(
              await _resolveChild(ctx, ref),
              doc,
              status,
            ),
          ),
        );
    }
    throw _ToolError('Bilinmeyen araç: $name');
  }

  Future<String?> _clash(
    DateTime start,
    int minutes, {
    String? ignoreId,
  }) async {
    final c = await db.overlapping(start, minutes, ignoreId: ignoreId);
    if (c.isEmpty) return null;
    return 'aynı saatte ${c.map((v) => '${_hm.format(v.appointment.startsAt)} ${v.displayName}').join(', ')} var';
  }

  Future<String> _apptLabel(Appointment a) async {
    final k = kids.where((k) => k.id == a.childId).firstOrNull;
    final who = k?.fullName ?? (a.title.isEmpty ? 'İsimsiz' : a.title);
    return '$who, ${_when(a.startsAt)}';
  }

  String _ref(String apptId) => _apptRefs.entries
      .firstWhere(
        (e) => e.value == apptId,
        orElse: () {
          final r = 'R${_apptRefs.length + 1}';
          _apptRefs[r] = apptId;
          return MapEntry(r, apptId);
        },
      )
      .key;

  String _refOf(String childId) =>
      _refs.entries.firstWhere((e) => e.value == childId).key;

  Future<String> _listAppointments(Map<String, dynamic> i) async {
    final from = _date(i['from']);
    final to = _date(i['to']).add(const Duration(days: 1));
    final childRef = (i['child'] as String?)?.trim() ?? '';
    final childId = childRef.isEmpty ? null : _child(childRef, allowNew: false);
    final rows = await db.watchAppointments(from, to).first;
    final list = [
      for (final v in rows)
        if (childId == null || v.appointment.childId == childId)
          {
            'kod': _ref(v.appointment.id),
            'cocuk': v.child == null ? v.displayName : _refOf(v.child!.id),
            'zaman': DateFormat(
              "yyyy-MM-dd'T'HH:mm EEEE",
              'tr_TR',
            ).format(v.appointment.startsAt),
            'tur': v.appointment.kind.name,
            'dakika': v.appointment.durationMin,
            'durum': v.appointment.status.name,
          },
    ];
    return list.isEmpty ? 'Bu aralıkta randevu yok.' : jsonEncode(list);
  }

  Future<String> _summary(Map<String, dynamic> i) async {
    final id = _child(i['child'], allowNew: false)!;
    final k = kids.firstWhere((k) => k.id == id);
    final acc = await db.account(id);
    final docs = documentRowsFor((await db.watchDocumentStatuses().first)[id]);
    final appts =
        await (db.select(db.appointments)
              ..where((a) => a.childId.equals(id))
              ..orderBy([(a) => OrderingTerm.desc(a.startsAt)]))
            .get();
    final past = appts.where((a) => !a.startsAt.isAfter(now)).take(5);
    final next = appts
        .where((a) => a.startsAt.isAfter(now))
        .toList()
        .reversed
        .take(3);
    return jsonEncode({
      'ad': _refOf(id),
      'durum': k.status.label,
      'bakiye_tl': acc.balance,
      'pakette_kalan_seans': acc.sessionsLeft,
      'eksik_belgeler': [
        for (final d in docs)
          if (d.isMissing) d.kind.label,
      ],
      'son_seanslar': [
        for (final a in past)
          {
            'kod': _ref(a.id),
            'tarih': _iso.format(a.startsAt),
            'durum': a.status.label,
            if (a.note.isNotEmpty) 'not': a.note,
          },
      ],
      'gelecek_randevular': [
        for (final a in next) {'kod': _ref(a.id), 'zaman': _when(a.startsAt)},
      ],
      'not': 'Haftalık gelişim raporları henüz bu uygulamada yok; seans notları gösteriliyor.',
    });
  }
}
