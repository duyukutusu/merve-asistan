/// Veli portalından (Supabase) gelen veriyi uygulamaya aktarır. Veri ya
/// elle indirilen dosyadan (tools/portal_export.sql) ya da doğrudan portaldan
/// (portal_client.dart) gelir; ikisi de aynı biçimdedir.
///
/// Portal kimlikleri (UUID) burada da kimlik olarak kullanılır, bu yüzden
/// aynı veri iki kez gelince çift kayıt olmaz. Dosyadan içe aktarmada zaten
/// olan kayda dokunulmaz; eşitlemede ([mirror]) portaldan gelmiş kayıtlar
/// portaldakiyle aynı yapılır, portalda silinenler uygulamadan da silinir.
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
    if (v is! Map) throw const FormatException(_notExport);
    return PortalExport.fromJson(v.cast<String, dynamic>());
  }

  factory PortalExport.fromJson(Json v) {
    if (v['format'] != 'veli-portal-export' || v['version'] != 1) {
      throw const FormatException(_notExport);
    }
    return PortalExport._(v);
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
  int childrenUpdated = 0;
  int appointmentsAdded = 0;
  int appointmentsUpdated = 0;
  int paymentsAdded = 0;
  int paymentsUpdated = 0;
  int healthAdded = 0;
  int healthUpdated = 0;

  /// Portalda silindiği için uygulamadan da silinen kayıtlar (eşitleme).
  int removed = 0;

  int get added => childrenAdded + appointmentsAdded + paymentsAdded;
  int get updated =>
      childrenUpdated + appointmentsUpdated + paymentsUpdated + healthUpdated;

  /// Uygulamada portaldan gelmemiş ama aynı adı taşıyan çocuklar.
  final List<String> nameClashes = [];

  /// Bunlardan biri bile varsa hiçbir şey yazılmaz.
  final List<String> problems = [];

  /// Yazmayı engellemeyen farklar (eşitleme): ör. uygulamada satılan paket
  /// yüzünden portaldakinden farklı bakiye.
  final List<String> warnings = [];

  /// Veritabanına yazıldı mı (önizlemede ve sorun varsa hayır).
  bool applied = false;
}

class _Rollback implements Exception {}

extension PortalImport on AppDatabase {
  /// [apply] false ise her şey yapılır, kontrol edilir ve geri alınır:
  /// önizleme ile gerçek aktarma aynı kodu çalıştırır.
  ///
  /// [mirror] true ise (portaldan eşitleme) portaldan gelmiş kayıtlar
  /// güncellenir ve portalda olmayanlar silinir. Uygulamada açılan kayıtlara
  /// ve portalda karşılığı olmayan alanlara (kod, okul, paket, belge, makbuz
  /// no) dokunulmaz.
  Future<ImportReport> importPortal(
    PortalExport e, {
    required bool apply,
    bool mirror = false,
  }) async {
    final r = ImportReport();
    try {
      await transaction(() async {
        await _import(e, r, mirror);
        if (!apply || r.problems.isNotEmpty) throw _Rollback();
      });
      r.applied = true;
    } on _Rollback {
      // Bilerek geri alındı; rapor dolu.
    }
    return r;
  }

  Future<void> _import(PortalExport e, ImportReport r, bool mirror) async {
    final marked = await select(portalRows).get();
    if (mirror &&
        e.children.isEmpty &&
        marked.any((m) => m.kind == 'children')) {
      // Yanlış hesapla girilince RLS boş liste döndürür; her şeyi silme.
      _bad(r, 'Portaldan hiç çocuk gelmedi. Klinik hesabıyla mı girildi?');
      return;
    }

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
      final old = existingKids[id];
      if (old != null && !mirror) {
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
      final gs = e.guardians.where((g) => g['child_id'] == id);
      final guardianName = _join(
        gs.map((g) => g['full_name'] as String?),
        ' / ',
      );
      final guardianPhone = _join(gs.map((g) => g['phone'] as String?), ' / ');
      final birthDate = _date(c['birth_date']);
      if (old != null) {
        final notes = _mergeNote(old.notes, _childNote(c));
        if (old.fullName == name &&
            _same(old.birthDate, birthDate) &&
            old.status == status &&
            old.guardianName == guardianName &&
            old.guardianPhone == guardianPhone &&
            old.notes == notes) {
          r.childrenExisting++;
          continue;
        }
        await (update(children)..where((k) => k.id.equals(id))).write(
          ChildrenCompanion(
            fullName: Value(name),
            birthDate: Value(birthDate),
            status: Value(status),
            guardianName: Value(guardianName),
            guardianPhone: Value(guardianPhone),
            notes: Value(notes),
          ),
        );
        r.childrenUpdated++;
        continue;
      }
      if (existingKids.values.any(
        (k) => k.fullName.toLowerCase() == name.toLowerCase(),
      )) {
        r.nameClashes.add(name);
      }
      await into(children).insert(
        ChildrenCompanion.insert(
          id: Value(id),
          code: await nextChildCode(),
          fullName: name,
          birthDate: Value(birthDate),
          status: Value(status),
          guardianName: Value(guardianName),
          guardianPhone: Value(guardianPhone),
          notes: Value(_childNote(c)),
          createdAt: Value(_date(c['created_at'])!),
        ),
      );
      added.add(id);
      r.childrenAdded++;
    }

    final healthOf = {for (final h in e.health) h['child_id'] as String: h};
    final kidsHere = mirror
        ? names.keys.where(
            (id) => existingKids.containsKey(id) || added.contains(id),
          )
        : added;
    for (final id in kidsHere) {
      final h = healthOf[id] ?? const <String, dynamic>{};
      String s(String k) => (h[k] as String? ?? '').trim();
      final fields = [
        s('medical_history'),
        s('allergies'),
        s('medications'),
        s('referring_md'),
        s('assessment_summary'),
      ];
      final empty = fields.every((v) => v.isEmpty);
      final row = ChildHealthCompanion.insert(
        childId: id,
        medicalHistory: Value(fields[0]),
        allergies: Value(fields[1]),
        medications: Value(fields[2]),
        referringMd: Value(fields[3]),
        assessmentSummary: Value(fields[4]),
      );
      if (added.contains(id)) {
        if (empty) continue;
        await into(childHealth).insert(row);
        r.healthAdded++;
        continue;
      }
      final old = await (select(
        childHealth,
      )..where((x) => x.childId.equals(id))).getSingleOrNull();
      if (empty) {
        if (old == null) continue;
        await (delete(childHealth)..where((x) => x.childId.equals(id))).go();
      } else {
        if (old != null &&
            old.medicalHistory == fields[0] &&
            old.allergies == fields[1] &&
            old.medications == fields[2] &&
            old.referringMd == fields[3] &&
            old.assessmentSummary == fields[4]) {
          continue;
        }
        await into(childHealth).insertOnConflictUpdate(row);
      }
      r.healthUpdated++;
    }

    final existingAppts = {
      for (final a in await select(appointments).get()) a.id: a,
    };
    for (final s in e.sessions) {
      final id = s['id'] as String;
      final old = existingAppts[id];
      if (old != null && !mirror) continue;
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
      final childId = s['child_id'] as String;
      final startsAt = _date(s['scheduled_at'])!;
      final note = [
        _labelled('Yapılanlar', s['activities_done']),
        _labelled('Veliye not', s['therapist_note']),
        _labelled('Özel not', s['private_note']),
      ].where((l) => l.isNotEmpty).join('\n');
      if (old != null) {
        // Uygulamada paketten düşülmüş seansın ücreti paketten gelir.
        if (old.packageId != null) fee = old.fee;
        if (old.childId == childId &&
            _same(old.startsAt, startsAt) &&
            old.status == status &&
            old.fee == fee &&
            old.note == note) {
          continue;
        }
        await (update(appointments)..where((a) => a.id.equals(id))).write(
          AppointmentsCompanion(
            childId: Value(childId),
            startsAt: Value(startsAt),
            status: Value(status),
            fee: Value(fee),
            note: Value(note),
          ),
        );
        r.appointmentsUpdated++;
        continue;
      }
      await into(appointments).insert(
        AppointmentsCompanion.insert(
          id: Value(id),
          childId: Value(childId),
          kind: AppointmentKind.seans,
          startsAt: startsAt,
          status: Value(status),
          fee: Value(fee),
          note: Value(note),
        ),
      );
      r.appointmentsAdded++;
    }

    final existingPays = {
      for (final p in await select(payments).get()) p.id: p,
    };
    for (final p in e.payments) {
      final id = p['id'] as String;
      final old = existingPays[id];
      if (old != null && !mirror) continue;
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
      final childId = p['child_id'] as String;
      final paidOn = _date(p['paid_at'])!;
      final note = _join([prefix, p['note'] as String?], ' · ');
      if (old != null) {
        if (old.childId == childId &&
            old.amount == amount &&
            _same(old.paidOn, paidOn) &&
            old.method == method &&
            old.note == note) {
          continue;
        }
        await (update(payments)..where((x) => x.id.equals(id))).write(
          PaymentsCompanion(
            childId: Value(childId),
            amount: Value(amount),
            paidOn: Value(paidOn),
            method: Value(method),
            note: Value(note),
          ),
        );
        r.paymentsUpdated++;
        continue;
      }
      await into(payments).insert(
        PaymentsCompanion.insert(
          id: Value(id),
          childId: childId,
          amount: amount,
          paidOn: paidOn,
          method: method,
          timing: PaymentTiming.seansta,
          note: Value(note),
        ),
      );
      r.paymentsAdded++;
    }

    // Portaldan gelmiş olup portalda artık olmayanlar silinir; sonra
    // gelen her kayıt "portaldan" diye işaretlenir.
    final portalIds = {
      'payments': {for (final p in e.payments) p['id'] as String},
      'appointments': {for (final s in e.sessions) s['id'] as String},
      'children': {for (final c in e.children) c['id'] as String},
    };
    if (mirror) {
      for (final MapEntry(key: kind, value: ids) in portalIds.entries) {
        for (final m in marked) {
          if (m.kind != kind || ids.contains(m.id)) continue;
          final n = await customUpdate(
            'DELETE FROM $kind WHERE id = ?',
            variables: [Variable.withString(m.id)],
            updateKind: UpdateKind.delete,
            updates: {
              switch (kind) {
                'payments' => payments,
                'appointments' => appointments,
                _ => children,
              },
            },
          );
          r.removed += n;
          await (delete(
            portalRows,
          )..where((x) => x.kind.equals(kind) & x.id.equals(m.id))).go();
        }
      }
    }
    for (final MapEntry(key: kind, value: ids) in portalIds.entries) {
      for (final id in ids) {
        await into(portalRows).insert(
          PortalRowsCompanion.insert(kind: kind, id: id),
          mode: InsertMode.insertOrIgnore,
        );
      }
    }

    // Yeni gelen her çocuğun bakiyesi portaldakiyle aynı olmalı. Eşitlemede
    // eski çocuklarda fark olabilir (uygulamada satılan paket, elle girilen
    // ödeme); o zaman yalnızca uyarılır.
    for (final b in e.balances) {
      final id = b['child_id'] as String;
      final isNew = added.contains(id);
      if (!isNew && !(mirror && names.containsKey(id))) continue;
      final portal =
          (b['total_fee'] as num).toDouble() -
          (b['total_paid'] as num).toDouble();
      final here = (await account(id)).balance;
      if (here != portal) {
        final msg =
            '${names[id]}: bakiye portalda ${portal.round()} ₺, '
            'uygulamada $here ₺';
        isNew ? _bad(r, msg) : r.warnings.add(msg);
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

/// Veritabanı saniyeye yuvarlar; karşılaştırma da öyle yapılır.
bool _same(DateTime? a, DateTime? b) => a == null || b == null
    ? a == b
    : a.millisecondsSinceEpoch ~/ 1000 == b.millisecondsSinceEpoch ~/ 1000;

/// Notun "Portaldan:" satırı portaldakiyle değiştirilir, Merve'nin
/// uygulamada yazdığı diğer satırlar kalır.
String _mergeNote(String old, String portalLine) => [
  ...old.split('\n').where((l) => !l.startsWith('Portaldan:')),
  portalLine,
].where((l) => l.trim().isNotEmpty).join('\n');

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

/// Portal eşitleme ayarları.
extension PortalSyncSettings on AppDatabase {
  static const onStartKey = 'portal_sync_on_start';
  static const lastSyncKey = 'portal_last_sync';

  Future<String?> _setting(String key) async => (await (select(
    settings,
  )..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _set(String key, String value) => into(settings)
      .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

  Future<bool> portalSyncOnStart() async =>
      await _setting(onStartKey) == 'true';

  Future<void> setPortalSyncOnStart(bool on) => _set(onStartKey, '$on');

  Future<DateTime?> portalLastSync() async =>
      DateTime.tryParse(await _setting(lastSyncKey) ?? '');

  Future<void> setPortalLastSync(DateTime t) =>
      _set(lastSyncKey, t.toIso8601String());
}
