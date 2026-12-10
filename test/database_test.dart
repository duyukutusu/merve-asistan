import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merve_asistan/data/database.dart';
import 'package:merve_asistan/data/enums.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  // Test verisi uydurmadır.
  Future<String> child() => db.addChild(fullName: 'Deneme Çocuk');

  test('çocuk kodları sırayla verilir', () async {
    await child();
    await child();
    expect(await db.nextChildCode(), 'C-003');
  });

  test('belge kaydı yoksa zorunlu belgeler eksik görünür', () async {
    final id = await child();
    var rows = documentRowsFor((await db.watchDocumentStatuses().first)[id]);
    expect(
      rows.where((r) => r.isMissing).length,
      DocumentKind.values.where((k) => k.required).length,
    );

    await db.setDocumentStatus(
      id,
      DocumentKind.aydinlatmaMetni,
      DocumentStatus.tamamlandi,
    );
    await db.setDocumentStatus(
      id,
      DocumentKind.aydinlatmaMetni,
      DocumentStatus.tamamlandi,
    );
    rows = documentRowsFor((await db.watchDocumentStatuses().first)[id]);
    expect(
      rows.firstWhere((r) => r.kind == DocumentKind.aydinlatmaMetni).isMissing,
      isFalse,
    );
  });

  test('çakışan randevu bulunur, iptal edilen ve kendisi sayılmaz', () async {
    final id = await child();
    final t = DateTime(2026, 12, 14, 10);
    final a = await db.addAppointment(
      childId: id,
      kind: AppointmentKind.seans,
      startsAt: t,
    );
    expect(
      await db.overlapping(t.add(const Duration(minutes: 30)), 40),
      hasLength(1),
    );
    expect(
      await db.overlapping(t.add(const Duration(minutes: 40)), 40),
      isEmpty,
    );
    expect(await db.overlapping(t, 40, ignoreId: a), isEmpty);
    await db.setAppointmentStatus(a, AppointmentStatus.iptal);
    expect(await db.overlapping(t, 40), isEmpty);
  });

  test(
    '10 seanslık paket seans yapıldıkça azalır, bitince ücret yazılır',
    () async {
      final id = await child();
      await db.sellPackage(id, PriceKind.onluProgram);
      await db.addPayment(
        childId: id,
        amount: 25000,
        method: PaymentMethod.iban,
        timing: PaymentTiming.pesin,
      );

      for (var i = 0; i < 11; i++) {
        final a = await db.addAppointment(
          childId: id,
          kind: AppointmentKind.seans,
          startsAt: DateTime(2026, 12, 1 + i, 10),
        );
        await db.setAppointmentStatus(a, AppointmentStatus.yapildi);
      }
      final acc = await db.account(id);
      expect(acc.sessionsLeft, 0);
      expect(acc.balance, 3000, reason: '11. seans tek seans fiyatından');
    },
  );

  test(
    'gelmedi varsayılan olarak paketten düşmez, ayar açılınca düşer',
    () async {
      final id = await child();
      await db.sellPackage(id, PriceKind.onluProgram);
      final a = await db.addAppointment(
        childId: id,
        kind: AppointmentKind.seans,
        startsAt: DateTime(2026, 12, 1),
      );
      await db.setAppointmentStatus(a, AppointmentStatus.gelmedi);
      expect((await db.account(id)).sessionsLeft, 10);

      await db.setDeductNoShow(true);
      await db.setAppointmentStatus(a, AppointmentStatus.gelmedi);
      expect((await db.account(id)).sessionsLeft, 9);

      await db.setAppointmentStatus(a, AppointmentStatus.iptal);
      expect((await db.account(id)).sessionsLeft, 10);
    },
  );

  test('başlangıç paketi değerlendirmeyi ve 3 seansı karşılar', () async {
    final id = await child();
    await db.sellPackage(id, PriceKind.baslangicPaketi);
    final d = await db.addAppointment(
      childId: id,
      kind: AppointmentKind.degerlendirme,
      startsAt: DateTime(2026, 12, 1),
    );
    await db.setAppointmentStatus(d, AppointmentStatus.yapildi);
    final acc = await db.account(id);
    expect(acc.charged, 10000);
    expect(acc.sessionsLeft, 3);
  });

  test('zam sonrası eski paketin fiyatı değişmez', () async {
    final id = await child();
    await db.sellPackage(id, PriceKind.onluProgram);
    await db.setPrice(PriceKind.onluProgram, 30000);
    await db.sellPackage(id, PriceKind.onluProgram);
    expect((await db.account(id)).charged, 55000);
  });

  test('paketsiz haftalık ödeyen ailenin bakiyesi', () async {
    final id = await child();
    for (var i = 0; i < 2; i++) {
      final a = await db.addAppointment(
        childId: id,
        kind: AppointmentKind.seans,
        startsAt: DateTime(2026, 12, 1 + i),
      );
      await db.setAppointmentStatus(a, AppointmentStatus.yapildi);
    }
    await db.addPayment(
      childId: id,
      amount: 3000,
      method: PaymentMethod.nakit,
      timing: PaymentTiming.seansta,
    );
    expect((await db.account(id)).balance, 3000);
  });
}
