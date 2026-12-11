import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merve_asistan/data/database.dart';
import 'package:merve_asistan/data/enums.dart';
import 'package:merve_asistan/data/portal_import.dart';

/// Uydurma veri: tools/portal_fake_data.sql + tools/portal_export.sql
/// çalıştırılıp Supabase'in "Download CSV" biçiminde kaydedildi.
final csv = File('test/fixtures/portal_export.csv').readAsStringSync();

const kid1 = '11111111-0000-0000-0000-000000000001';
const kid2 = '11111111-0000-0000-0000-000000000002';
const kid3 = '11111111-0000-0000-0000-000000000003';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> count(String table) async =>
      (await db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle())
          .read<int>('n');

  test('CSV, düz JSON ve "Copy as JSON" biçimleri okunur', () {
    final fromCsv = PortalExport.parse(csv);
    expect(fromCsv.children, hasLength(3));

    final json = jsonEncode(
      jsonDecode(
        csv
            .substring(csv.indexOf('\n') + 1)
            .trim()
            .replaceAll('""', '"')
            .replaceFirst(RegExp(r'^"'), '')
            .replaceFirst(RegExp(r'"$'), ''),
      ),
    );
    expect(PortalExport.parse(json).sessions, hasLength(5));
    expect(
      PortalExport.parse(
        jsonEncode([
          {'portal_export': jsonDecode(json)},
        ]),
      ).payments,
      hasLength(2),
    );
    expect(
      () => PortalExport.parse('{"a": 1}'),
      throwsA(isA<FormatException>()),
    );
  });

  test('önizleme hiçbir şey yazmaz', () async {
    final r = await db.importPortal(PortalExport.parse(csv), apply: false);
    expect(r.applied, isFalse);
    expect(r.problems, isEmpty);
    expect(r.childrenAdded, 3);
    expect(r.appointmentsAdded, 5);
    expect(r.paymentsAdded, 2);
    expect(r.healthAdded, 1);
    expect(await count('children'), 0);
    expect(await count('appointments'), 0);
  });

  test('aktarma: alanlar eşlenir, bakiyeler portalla aynı', () async {
    final r = await db.importPortal(PortalExport.parse(csv), apply: true);
    expect(r.applied, isTrue);
    expect(r.problems, isEmpty);

    final kids = {for (final c in await db.select(db.children).get()) c.id: c};
    // Kodlar portala kayıt sırasıyla: Üç (2025-12), Bir (2026-01), İki.
    expect(kids[kid3]!.code, 'C-001');
    expect(kids[kid1]!.code, 'C-002');
    expect(kids[kid2]!.code, 'C-003');
    expect(kids[kid1]!.fullName, 'Çocuk Bir');
    expect(kids[kid1]!.status, ChildStatus.aktif);
    expect(kids[kid2]!.status, ChildStatus.araVerdi);
    expect(kids[kid3]!.status, ChildStatus.tamamladi);
    expect(kids[kid1]!.guardianName, 'Anne Bir / Baba Bir');
    expect(kids[kid1]!.guardianPhone, '05550000001 / 05550000002');
    expect(kids[kid1]!.notes, contains('otizm, duyusal'));
    expect(kids[kid1]!.birthDate, DateTime(2021, 3, 4));

    final health = await db.watchHealth(kid1).first;
    expect(health!.referringMd, 'Dr. Deneme');
    // Tamamen boş sağlık kaydı aktarılmaz.
    expect(await db.watchHealth(kid2).first, isNull);

    final appts = {
      for (final a in await db.select(db.appointments).get()) a.id: a,
    };
    final done = appts['22222222-0000-0000-0000-000000000001']!;
    expect(done.status, AppointmentStatus.yapildi);
    expect(done.fee, 2500);
    expect(done.note, contains('Özel not: Uydurma özel not'));
    // Gelmedi / iptal / planlı seansa ücret yazılmaz (portal da saymıyor).
    expect(appts['22222222-0000-0000-0000-000000000002']!.fee, isNull);
    expect(appts['22222222-0000-0000-0000-000000000004']!.fee, isNull);
    // UTC saat doğru ana çevrilir.
    expect(
      appts['22222222-0000-0000-0000-000000000005']!.startsAt.toUtc(),
      DateTime.utc(2026, 1, 5, 21, 30),
    );

    final pays = await db.select(db.payments).get();
    final other = pays.firstWhere((p) => p.childId == kid3);
    expect(other.method, PaymentMethod.nakit);
    expect(other.note, 'Portalda: diğer · elden');

    expect((await db.account(kid1)).balance, 500);
    expect((await db.account(kid3)).balance, 0);
  });

  test('aynı dosya iki kez yüklenince çift kayıt olmaz', () async {
    await db.importPortal(PortalExport.parse(csv), apply: true);
    final r = await db.importPortal(PortalExport.parse(csv), apply: true);
    expect(r.childrenAdded, 0);
    expect(r.childrenExisting, 3);
    expect(r.appointmentsAdded, 0);
    expect(await count('children'), 3);
    expect(await count('appointments'), 5);
    expect(await count('payments'), 2);
  });

  test('elle girilmiş aynı adlı çocuk uyarılır', () async {
    await db.addChild(fullName: 'Çocuk Bir');
    final r = await db.importPortal(PortalExport.parse(csv), apply: false);
    expect(r.nameClashes, ['Çocuk Bir']);
    // Elle girilen C-001'i aldı; portaldan gelenler sonrasından devam eder.
  });

  test(
    'kuruşlu tutar ya da tutmayan bakiye varsa hiçbir şey yazılmaz',
    () async {
      final data = PortalExport.parse(csv);
      data.payments.first['amount'] = 2000.5;
      final r = await db.importPortal(data, apply: true);
      expect(r.applied, isFalse);
      expect(r.problems, hasLength(2)); // kuruşlu ödeme + bakiye farkı
      expect(await count('children'), 0);
      expect(await count('payments'), 0);
    },
  );

  test('Windows/Mac denemesi için deneme verisi sorunsuz aktarılır', () async {
    final r = await db.importPortal(
      PortalExport.parse(File('tools/deneme-verisi.json').readAsStringSync()),
      apply: true,
    );
    expect(r.problems, isEmpty);
    expect(r.childrenAdded, 3);
    expect(r.appointmentsAdded, 13);
  });

  test('sürüm 1 veritabanına sağlık tablosu eklenir', () async {
    final dir = await Directory.systemTemp.createTemp('merve');
    final file = File('${dir.path}/db.sqlite');
    var v = AppDatabase(NativeDatabase(file));
    await v.customStatement('DROP TABLE child_health');
    await v.customStatement('PRAGMA user_version = 1');
    await v.close();

    v = AppDatabase(NativeDatabase(file));
    await v.addChild(fullName: 'Deneme Çocuk');
    final id = (await v.select(v.children).getSingle()).id;
    await v
        .into(v.childHealth)
        .insert(ChildHealthCompanion.insert(childId: id));
    expect(await v.watchHealth(id).first, isNotNull);
    await v.close();
    await dir.delete(recursive: true);
  });
}
