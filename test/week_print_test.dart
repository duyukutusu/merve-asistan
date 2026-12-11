import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:merve_asistan/data/database.dart';
import 'package:merve_asistan/data/enums.dart';
import 'package:merve_asistan/ui/common.dart';
import 'package:merve_asistan/ui/week_print.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test(
    'hafta tek sayfalık A4 PDF olur, Türkçe harfler gömülü fonttan',
    () async {
      // Uydurma test verisi.
      final db = AppDatabase(NativeDatabase.memory());
      final id = await db.addChild(
        fullName: 'Çağrı Işıkgöz',
        status: ChildStatus.aktif,
      );
      final monday = weekStart(DateTime(2026, 12, 9));
      await db.addAppointment(
        childId: id,
        kind: AppointmentKind.seans,
        startsAt: monday.add(const Duration(hours: 10)),
      );
      await db.addAppointment(
        title: 'Yeni Aile Şükrü',
        kind: AppointmentKind.degerlendirme,
        startsAt: monday.add(const Duration(days: 4, hours: 17, minutes: 30)),
      );
      final items = await db
          .watchAppointments(monday, monday.add(const Duration(days: 7)))
          .first;
      await db.close();

      final bytes = await buildWeekPdf(monday, items);
      final text = String.fromCharCodes(bytes);
      expect(text.startsWith('%PDF'), isTrue);
      expect(RegExp(r'/Type\s*/Page\b').allMatches(text).length, 1);
      expect(text, contains('PlusJakartaSans'));

      final out = Platform.environment['WEEK_PDF_OUT'];
      if (out != null) File(out).writeAsBytesSync(bytes);
    },
  );
}
