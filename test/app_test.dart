import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:merve_asistan/data/database.dart';
import 'package:merve_asistan/data/enums.dart';
import 'package:merve_asistan/ui/app.dart';
import 'package:merve_asistan/ui/common.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('tr_TR'));

  Future<AppDatabase> seeded() async {
    // Uydurma test verisi.
    final db = AppDatabase(NativeDatabase.memory());
    final id = await db.addChild(
      fullName: 'Deneme Çocuk',
      status: ChildStatus.aktif,
    );
    final monday = weekStart(DateTime.now());
    await db.addAppointment(
      childId: id,
      kind: AppointmentKind.seans,
      startsAt: monday.add(const Duration(hours: 10)),
    );
    await db.addAppointment(
      title: 'Yeni Aile',
      kind: AppointmentKind.degerlendirme,
      startsAt: monday.add(const Duration(days: 1, hours: 14)),
    );
    await db.sellPackage(id, PriceKind.onluProgram);
    return db;
  }

  Future<void> pumpApp(WidgetTester tester, AppDatabase db, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MerveAsistanApp(db: db));
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [
    ('mac', const Size(1280, 800)),
    ('iphone', const Size(390, 844)),
  ]) {
    testWidgets('$name: takvim, çocuklar, belgeler, ödemeler açılır', (
      tester,
    ) async {
      final db = await tester.runAsync(seeded);
      await pumpApp(tester, db!, size);

      // Uygulama asistan ekranıyla açılır.
      expect(find.text('Ne yapalım?'), findsOneWidget);
      await tester.tap(find.text('Takvim').last);
      await tester.pumpAndSettle();
      expect(find.text('Hafta'), findsOneWidget);
      expect(find.textContaining('Deneme Çocuk'), findsOneWidget);
      expect(find.textContaining('Yeni Aile'), findsOneWidget);
      expect(find.byTooltip('Haftayı yazdır'), findsOneWidget);

      await tester.tap(find.text('Ay'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Haftayı yazdır'), findsNothing);
      // Mac'te isimler, iPhone'da günlük randevu sayısı görünür.
      expect(
        name == 'mac'
            ? find.textContaining('Deneme Çocuk')
            : find.byWidgetPredicate(
                (w) => w is Text && w.semanticsLabel == '1 randevu',
              ),
        findsWidgets,
      );

      await tester.tap(find.text('Çocuklar').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('10 seans kaldı'), findsOneWidget);
      expect(find.text('25.000 ₺'), findsOneWidget);

      await tester.tap(find.text('Belgeler').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('KVKK aydınlatma metni'), findsOneWidget);

      await tester.tap(find.text('Ödemeler').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('toplam 25.000 ₺ alacak'), findsOneWidget);

      await tester.runAsync(db.close);
    });
  }
}
