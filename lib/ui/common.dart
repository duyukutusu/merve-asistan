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

/// Ekranın üst kısmı: büyük başlık, isteğe bağlı alt satır ve sağda düğmeler.
/// Dar ekranda düğmeler başlığın altına iner.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.leading,
  });
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: narrow ? t.titleLarge : t.headlineMedium,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: t.bodyMedium?.copyWith(color: t.bodySmall?.color),
          ),
        ],
      ],
    );
    final bar = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          narrow ? 16 : 32,
          narrow ? 12 : 28,
          narrow ? 16 : 32,
          16,
        ),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ?leading,
                      Expanded(child: heading),
                    ],
                  ),
                  if (actions.isNotEmpty) ...[const SizedBox(height: 12), bar],
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 8)],
                  Expanded(child: heading),
                  const SizedBox(width: 16),
                  bar,
                ],
              ),
      ),
    );
  }
}

/// Beyaz, ince kenarlı içerik alanı.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

/// Ekran kenarından içerik boşluğu (Mac'te geniş, iPhone'da dar).
EdgeInsets pagePadding(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 700
    ? const EdgeInsets.fromLTRB(16, 0, 16, 96)
    : const EdgeInsets.fromLTRB(32, 0, 32, 32);

/// Adın baş harfleriyle yuvarlak rozet.
class Initials extends StatelessWidget {
  const Initials(this.name, {super.key, this.size = 40});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final letters = parts.take(2).map((p) => p.characters.first).join();
    final cs = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          shape: BoxShape.circle,
        ),
        child: Text(
          letters.toUpperCase(),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: size * 0.36,
            color: cs.primary,
          ),
        ),
      ),
    );
  }
}

/// Küçük renkli etiket (borç, eksik belge).
class Tag extends StatelessWidget {
  const Tag(
    this.text, {
    super.key,
    required this.color,
    required this.background,
    this.icon,
  });
  final String text;
  final Color color;
  final Color background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
        ],
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}
