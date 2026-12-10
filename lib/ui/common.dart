import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';

/// Veritabanını ağaçtaki her ekrana verir.
class DbScope extends InheritedWidget {
  const DbScope({super.key, required this.db, required super.child});
  final AppDatabase db;

  static AppDatabase of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DbScope>()!.db;

  @override
  bool updateShouldNotify(DbScope oldWidget) => db != oldWidget.db;
}

final _money = NumberFormat.decimalPattern('tr_TR');
String tl(int amount) => '${_money.format(amount)} ₺';

final dayMonth = DateFormat('d MMMM', 'tr_TR');
final dayMonthWeekday = DateFormat('d MMMM EEEE', 'tr_TR');
final monthYear = DateFormat('MMMM y', 'tr_TR');
final hm = DateFormat('HH:mm', 'tr_TR');
final shortWeekday = DateFormat('EEE', 'tr_TR');

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Haftanın pazartesisi.
DateTime weekStart(DateTime d) =>
    dateOnly(d).subtract(Duration(days: d.weekday - DateTime.monday));

void toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// "3.000" gibi yazılan tutarı sayıya çevirir.
int? parseAmount(String s) =>
    int.tryParse(s.replaceAll('.', '').replaceAll(' ', '').replaceAll('₺', ''));
