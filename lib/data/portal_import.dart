/// Veli portalından (Supabase) indirilen dışa aktarma dosyasını içe aktarır.
/// Dosyayı üreten sorgu: tools/portal_export.sql.
///
/// Portal kimlikleri (UUID) burada da kimlik olarak kullanılır, bu yüzden
/// aynı dosya iki kez yüklenince çift kayıt olmaz; zaten olan kayda
/// dokunulmaz.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import 'database.dart';
import 'enums.dart';

typedef Json = Map<String, dynamic>;

/// Dışa aktarma dosyasının içeriği.
class PortalExport {
  PortalExport._(this._data);
  final Json _data;

  /// Supabase SQL Editor'den gelen her biçimi okur: düz JSON, "Copy as JSON"
  /// (tek satırlık dizi) ya da "Download CSV" (başlık + tek hücre).
  factory PortalExport.parse(String text) {
    var t = text.trim();
    if (!t.startsWith('{') && !t.startsWith('[')) {
      // CSV: ilk satır sütun adı, ikincisi tırnaklı tek hücre.
      final nl = t.indexOf('\n');
      if (nl < 0) throw const FormatException(_notExport);
      t = t.substring(nl + 1).trim();
      if (t.startsWith('"') && t.endsWith('"')) {
        t = t.substring(1, t.length - 1).replaceAll('""', '"');
      }
    }
    dynamic v;
    try {
      v = jsonDecode(t);
    } on FormatException {
      throw const FormatException(_notExport);
    }
    if (v is List && v.length == 1) v = v.first;
    if (v is Map && v.length == 1 && v.containsKey('portal_export')) {
      v = v['portal_export'];
    }
    if (v is String) v = jsonDecode(v);
    if (v is! Map || v['format'] != 'veli-portal-export' || v['version'] != 1) {
      throw const FormatException(_notExport);
    }
    return PortalExport._(v.cast<String, dynamic>());
  }

  static const _notExport = 'Bu dosya veli portalı dışa aktarımı değil.';

  List<Json> _list(String key) =>
      (_data[key] as List? ?? const []).cast<Json>();

  List<Json> get children => _list('children');
  List<Json> get guardians => _list('guardians');
  List<Json> get health => _list('child_health');
  List<Json> get sessions => _list('sessions');
  List<Json> get payments => _list('payments');
  List<Json> get balances => _list('balances');
}

/// Bir içe aktarmanın (ya da önizlemenin) sonucu.
class ImportReport {
  int childrenAdded = 0;
  int childrenExisting = 0;
  int appointmentsAdded = 0;
  int paymentsAdded = 0;
  int healthAdded = 0;

  /// Uygulamada portaldan gelmemiş ama aynı adı taşıyan çocuklar.
  final List<String> nameClashes = [];

  /// Bunlardan biri bile varsa hiçbir şey yazılmaz.
  final List<String> problems = [];

  /// Veritabanına yazıldı mı (önizlemede ve sorun varsa hayır).
  bool applied = false;
}

class _Rollback implements Exception {}

extension PortalImport on AppDatabase {
  /// [apply] false ise her şey yapılır, kontrol edilir ve geri alınır:
  /// önizleme ile gerçek aktarma aynı kodu çalıştırır.
  Future<ImportReport> importPortal(
    PortalExport e, {
    required bool apply,
  }) async {
    final r = ImportReport();
    try {
      await transaction(() async {
        await _import(e, r);
        if (!apply || r.problems.isNotEmpty) throw _Rollback();
      });
      r.applied = true;
    } on _Rollback {
      // Bilerek geri alındı; rapor dolu.
    }
    return r;
  }

  Future<void> _import(PortalExport e, ImportReport r) async {
    final existingKids = {
      for (final c in await select(children).get()) c.id: c,
    };
    final names = <String, String>{};
    final added = <String>{};

    // Çocuklar, portala kayıt sırasıyla: kodlar da bu sırayla verilir.
    final kids = [...e.children]
      ..sort((a, b) => (a['created_at'] as String).compareTo(b['created_at']));
    for (final c in kids) {
      final id = c['id'] as String;
      final name = '${c['first_name']} ${c['last_name']}'.trim();
      names[id] = name;
      if (existingKids.containsKey(id)) {
        r.childrenExisting++;
        continue;
      }
      final status = switch (c['status']) {
        'active' => ChildStatus.aktif,
        'paused' => ChildStatus.araVerdi,
        'archived' => ChildStatus.tamamladi,
        final s => _bad(r, '$name: bilinmeyen durum "$s"'),
      };
      if (status == null) continue;
      if (existingKids.values.any(
        (k) => k.fullName.toLowerCase() == name.toLowerCase(),
      )) {
        r.nameClashes.add(name);
      }
      final gs = e.guardians.where((g) => g['child_id'] == id);
      await into(children).insert(
        ChildrenCompanion.insert(
          id: Value(id),
          code: await nextChildCode(),
          fullName: name,
          birthDate: Value(_date(c['birth_date'])),
          status: Value(status),
          guardianName: Value(
            _join(gs.map((g) => g['full_name'] as String?), ' / '),
          ),
          guardianPhone: Value(
            _join(gs.map((g) => g['phone'] as String?), ' / '),
          ),
          notes: Value(_childNote(c)),
          createdAt: Value(_date(c['created_at'])!),
        ),
      );
      added.add(id);
      r.childrenAdded++;
    }

    for (final h in e.health) {
      final id = h['child_id'] as String;
      if (!added.contains(id)) continue;
      String s(String k) => (h[k] as String? ?? '').trim();
      final row = ChildHealthCompanion.insert(
        childId: id,
        medicalHistory: Value(s('medical_history')),
        allergies: Value(s('allergies')),
        medications: Value(s('medications')),
        referringMd: Value(s('referring_md')),
        assessmentSummary: Value(s('assessment_summary')),
      );
      if ([
        row.medicalHistory,
        row.allergies,
        row.medications,
        row.referringMd,
        row.assessmentSummary,
      ].every((v) => v.value.isEmpty)) {
        continue;
      }
      await into(childHealth).insert(row);
      r.healthAdded++;
    }

    final existingAppts = {
      for (final a in await select(appointments).get()) a.id,
    };
    for (final s in e.sessions) {
      final id = s['id'] as String;
      if (existingAppts.contains(id)) continue;
      final who = names[s['child_id']] ?? '?';
      final status = switch (s['status']) {
        'planned' => AppointmentStatus.planlandi,
        'attended' => AppointmentStatus.yapildi,
        'no_show' => AppointmentStatus.gelmedi,
        'cancelled' => AppointmentStatus.iptal,
        final x => _bad(r, '$who: bilinmeyen seans durumu "$x"'),
      };
      if (status == null) continue;
      // Portal bakiyesi yalnızca yapılan seansların ücretini sayar.
      int? fee;
      if (status == AppointmentStatus.yapildi) {
        fee = _lira(r, s['fee_amount'], '$who seans ücreti');
        if (fee == 0) fee = null;
      }
      await into(appointments).insert(
        AppointmentsCompanion.insert(
          id: Value(id),
          childId: Value(s['child_id'] as String),
          kind: AppointmentKind.seans,
          startsAt: _date(s['scheduled_at'])!,
          status: Value(status),
          fee: Value(fee),
          note: Value(
            [
              _labelled('Yapılanlar', s['activities_done']),
              _labelled('Veliye not', s['therapist_note']),
              _labelled('Özel not', s['private_note']),
            ].where((l) => l.isNotEmpty).join('\n'),
          ),
        ),
      );
      r.appointmentsAdded++;
    }

    final existingPays = {for (final p in await select(payments).get()) p.id};
    for (final p in e.payments) {
      final id = p['id'] as String;
      if (existingPays.contains(id)) continue;
      final who = names[p['child_id']] ?? '?';
      final amount = _lira(r, p['amount'], '$who ödemesi');
      if (amount == null) continue;
      if (amount <= 0) {
        _bad(r, '$who: sıfır ya da eksi ödeme ($amount ₺)');
        continue;
      }
      final (method, prefix) = switch (p['method']) {
        'nfc' => (PaymentMethod.kart, ''),
        'havale' => (PaymentMethod.iban, ''),
        'nakit' => (PaymentMethod.nakit, ''),
        _ => (PaymentMethod.nakit, 'Portalda: diğer'),
      };
      await into(payments).insert(
        PaymentsCompanion.insert(
          id: Value(id),
          childId: p['child_id'] as String,
          amount: amount,
          paidOn: _date(p['paid_at'])!,
          method: method,
          timing: PaymentTiming.seansta,
          note: Value(_join([prefix, p['note'] as String?], ' · ')),
        ),
      );
      r.paymentsAdded++;
    }

    // Yeni gelen her çocuğun bakiyesi portaldakiyle aynı olmalı.
    for (final b in e.balances) {
      final id = b['child_id'] as String;
      if (!added.contains(id)) continue;
      final portal =
          (b['total_fee'] as num).toDouble() -
          (b['total_paid'] as num).toDouble();
      final here = (await account(id)).balance;
      if (here != portal) {
        _bad(
          r,
          '${names[id]}: bakiye portalda ${portal.round()} ₺, '
          'uygulamada $here ₺',
        );
      }
    }
  }
}

Null _bad(ImportReport r, String problem) {
  r.problems.add(problem);
  return null;
}

/// Portal tutarları kuruşludur (numeric); uygulama tam lira tutar.
int? _lira(ImportReport r, Object? v, String what) {
  final d = (v as num? ?? 0).toDouble();
  if (d != d.roundToDouble()) return _bad(r, '$what kuruşlu: $d ₺');
  return d.round();
}

/// Tarih ya da zaman damgası; UTC değerler cihazın saatine çevrilir.
DateTime? _date(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

String _join(Iterable<String?> parts, String sep) =>
    parts.map((p) => (p ?? '').trim()).where((p) => p.isNotEmpty).join(sep);

String _labelled(String label, Object? text) {
  final t = (text as String? ?? '').trim();
  return t.isEmpty ? '' : '$label: $t';
}

/// Portalda olup uygulamada karşılığı olmayan alanlar nota yazılır.
String _childNote(Json c) {
  final tags = (c['diagnosis_tags'] as List? ?? const []).join(', ');
  final fee = (c['default_fee'] as num? ?? 0).round();
  final parts = _join([
    if (tags.isNotEmpty) 'tanı etiketleri: $tags',
    if (c['started_at'] != null) 'başlangıç: ${c['started_at']}',
    if (fee > 0) 'seans ücreti: $fee ₺',
  ], '; ');
  return parts.isEmpty ? '' : 'Portaldan: $parts';
}
