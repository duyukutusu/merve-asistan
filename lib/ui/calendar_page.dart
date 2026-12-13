import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'appointment_dialogs.dart';
import 'common.dart';
import 'theme.dart';
import 'week_print.dart';

/// Takvimde gösterilen saat aralığı.
const _firstHour = 8;
const _lastHour = 21;

/// Bir dakikanın piksel karşılığı (1 saat = 72 px).
const _pxPerMin = 1.2;

/// Sürükle-bırak ve dokunmada zaman bu adıma yuvarlanır.
const _snapMin = 15;

enum _Mode { hafta, ay }

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  _Mode _mode = _Mode.hafta;
  DateTime _anchor = DateTime.now();

  DateTime get _from => _mode == _Mode.hafta
      ? weekStart(_anchor)
      : weekStart(DateTime(_anchor.year, _anchor.month, 1));

  DateTime get _to => _mode == _Mode.hafta
      ? _from.add(const Duration(days: 7))
      : _from.add(const Duration(days: 42));

  void _shift(int dir) => setState(() {
    _anchor = _mode == _Mode.hafta
        ? _anchor.add(Duration(days: 7 * dir))
        : DateTime(_anchor.year, _anchor.month + dir, 1);
  });

  String get _title {
    if (_mode == _Mode.ay) return monthYear.format(_anchor);
    final end = _from.add(const Duration(days: 6));
    return _from.month == end.month
        ? '${_from.day} – ${dayMonth.format(end)}'
        : '${dayMonth.format(_from)} – ${dayMonth.format(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return Scaffold(
      floatingActionButton: narrow
          ? FloatingActionButton.extended(
              heroTag: null,
              onPressed: () =>
                  showAddAppointment(context, initial: _defaultSlot()),
              icon: const Icon(Icons.add),
              label: const Text('Randevu'),
            )
          : null,
      body: StreamBuilder<List<AppointmentView>>(
        stream: db.watchAppointments(_from, _to),
        builder: (context, snap) {
          final items = snap.data ?? const [];
          final active = items
              .where((v) => v.appointment.status != AppointmentStatus.iptal)
              .length;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: _title,
                subtitle: snap.hasData
                    ? (active == 0 ? 'Randevu yok' : '$active randevu')
                    : null,
                actions: [
                  _Stepper(
                    onPrev: () => _shift(-1),
                    onToday: () => setState(() => _anchor = DateTime.now()),
                    onNext: () => _shift(1),
                  ),
                  SegmentedButton<_Mode>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    segments: const [
                      ButtonSegment(value: _Mode.hafta, label: Text('Hafta')),
                      ButtonSegment(value: _Mode.ay, label: Text('Ay')),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() => _mode = s.first),
                  ),
                  if (_mode == _Mode.hafta)
                    IconButton.outlined(
                      tooltip: 'Haftayı yazdır',
                      style: IconButton.styleFrom(
                        backgroundColor: Palette.kagit,
                        side: const BorderSide(color: Palette.cizgi),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.print_outlined),
                      onPressed: () => printWeek(db, _from),
                    ),
                  if (!narrow)
                    FilledButton.icon(
                      onPressed: () =>
                          showAddAppointment(context, initial: _defaultSlot()),
                      icon: const Icon(Icons.add),
                      label: const Text('Randevu ekle'),
                    ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: narrow
                      ? EdgeInsets.zero
                      : const EdgeInsets.fromLTRB(32, 0, 32, 24),
                  child: Panel(
                    child: _mode == _Mode.hafta
                        ? _WeekView(start: _from, items: items)
                        : _MonthView(
                            month: _anchor,
                            gridStart: _from,
                            items: items,
                            onDayTap: (d) => setState(() {
                              _anchor = d;
                              _mode = _Mode.hafta;
                            }),
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Yeni randevu için önerilen saat: bu haftadaysa bir sonraki tam saat.
  DateTime _defaultSlot() {
    final now = DateTime.now();
    final base = _from.isAfter(now) ? _from : now;
    return DateTime(
      base.year,
      base.month,
      base.day,
      (base.hour + 1).clamp(_firstHour, _lastHour - 1),
    );
  }
}

// ----------------------------------------------------------------- Hafta

class _WeekView extends StatelessWidget {
  const _WeekView({required this.start, required this.items});
  final DateTime start;
  final List<AppointmentView> items;

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
    const gridHeight = (_lastHour - _firstHour) * 60 * _pxPerMin;
    return LayoutBuilder(
      builder: (context, box) {
        // iPhone'da 7 gün sığmaz: sütunlar en az 110 px, yatay kaydırılır.
        const hourCol = 56.0;
        final colWidth = ((box.maxWidth - hourCol) / 7).clamp(110.0, 400.0);
        final today = dateOnly(DateTime.now());
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: hourCol + colWidth * 7,
            child: Column(
              children: [
                Row(
                  children: [
                    const SizedBox(width: hourCol),
                    for (final d in days)
                      SizedBox(
                        width: colWidth,
                        child: _DayHeader(day: d, today: d == today),
                      ),
                  ],
                ),
                const Divider(height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    child: SizedBox(
                      height: gridHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(width: hourCol, child: _HourLabels()),
                          for (final d in days)
                            SizedBox(
                              width: colWidth,
                              child: _DayColumn(
                                day: d,
                                today: d == today,
                                items: items
                                    .where(
                                      (v) =>
                                          dateOnly(v.appointment.startsAt) == d,
                                    )
                                    .toList(),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HourLabels extends StatelessWidget {
  const _HourLabels();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        for (var h = _firstHour; h < _lastHour; h++)
          Positioned(
            top: (h - _firstHour) * 60 * _pxPerMin + 4,
            right: 10,
            child: Text(
              '${h.toString().padLeft(2, '0')}:00',
              style: const TextStyle(
                fontSize: 12,
                color: Palette.soluk,
                fontFeatures: tabular,
              ),
            ),
          ),
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.today});
  final DateTime day;
  final bool today;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: today ? Palette.adacayi.withValues(alpha: 0.45) : null,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        children: [
          Text(
            shortWeekday.format(day),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: today ? Palette.yosun : Palette.soluk,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: today
                ? const BoxDecoration(
                    color: Palette.yosun,
                    shape: BoxShape.circle,
                  )
                : null,
            child: Text(
              '${day.day}',
              semanticsLabel: today ? 'Bugün, ${day.day}' : null,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: today ? Colors.white : Palette.murekkep,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.today,
    required this.items,
  });
  final DateTime day;
  final bool today;
  final List<AppointmentView> items;

  DateTime _timeAt(double dy) {
    final minutes = (dy / _pxPerMin / _snapMin).floor() * _snapMin;
    final clamped = minutes.clamp(0, (_lastHour - _firstHour) * 60 - _snapMin);
    return day.add(Duration(hours: _firstHour, minutes: clamped));
  }

  @override
  Widget build(BuildContext context) {
    const lines = Palette.cizgi;
    final now = DateTime.now();
    final nowMin = (now.hour - _firstHour) * 60 + now.minute;
    final showNow =
        today && nowMin >= 0 && nowMin < (_lastHour - _firstHour) * 60;
    return DragTarget<AppointmentView>(
      onAcceptWithDetails: (details) async {
        final box = context.findRenderObject()! as RenderBox;
        final local = box.globalToLocal(details.offset);
        await moveWithCheck(context, details.data, _timeAt(local.dy));
      },
      builder: (context, candidate, _) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) =>
            showAddAppointment(context, initial: _timeAt(d.localPosition.dy)),
        child: Container(
          decoration: BoxDecoration(
            color: candidate.isNotEmpty
                ? Palette.yosun.withValues(alpha: 0.08)
                : today
                ? Palette.adacayi.withValues(alpha: 0.25)
                : null,
            border: const Border(left: BorderSide(color: lines)),
          ),
          child: Stack(
            children: [
              for (var h = _firstHour; h < _lastHour; h++)
                Positioned(
                  top: (h - _firstHour) * 60 * _pxPerMin,
                  left: 0,
                  right: 0,
                  child: const Divider(height: 1, color: lines),
                ),
              for (final v in items) _positioned(context, v),
              if (showNow)
                Positioned(
                  top: nowMin * _pxPerMin - 5,
                  left: 0,
                  right: 0,
                  child: const _NowLine(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _positioned(BuildContext context, AppointmentView v) {
    final a = v.appointment;
    final top =
        ((a.startsAt.hour - _firstHour) * 60 + a.startsAt.minute) * _pxPerMin;
    final height = a.durationMin * _pxPerMin;
    final tile = _AppointmentTile(view: v, height: height);
    return Positioned(
      top: top,
      left: 2,
      right: 2,
      height: height,
      child: LongPressDraggable<AppointmentView>(
        data: v,
        // Bırakılan konum kartın üst kenarıdır.
        dragAnchorStrategy: (draggable, context, position) => Offset.zero,
        feedback: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(width: 120, child: tile),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: tile),
        child: GestureDetector(
          onTap: () => showAppointmentSheet(context, v),
          child: tile,
        ),
      ),
    );
  }
}

Color appointmentColor(BuildContext context, Appointment a) =>
    _tileColors(a).$1;

/// Randevu bloğunun (zemin, şerit) renkleri.
(Color, Color) _tileColors(Appointment a) => switch (a.status) {
  AppointmentStatus.iptal => (const Color(0xFFEFF1EC), Palette.cizgi),
  AppointmentStatus.gelmedi => (Palette.gulAcik, Palette.gul),
  _ => switch (a.kind) {
    AppointmentKind.degerlendirme => (Palette.balAcik, Palette.bal),
    AppointmentKind.gorusme => (
      const Color(0xFFE3EAF0),
      const Color(0xFF5B7A93),
    ),
    AppointmentKind.seans => (Palette.adacayi, Palette.yosun),
  },
};

class _AppointmentTile extends StatelessWidget {
  const _AppointmentTile({required this.view, required this.height});
  final AppointmentView view;
  final double height;

  @override
  Widget build(BuildContext context) {
    final a = view.appointment;
    final (bg, bar) = _tileColors(a);
    final cancelled = a.status == AppointmentStatus.iptal;
    final done = a.status == AppointmentStatus.yapildi;
    final icon = switch (a.status) {
      AppointmentStatus.yapildi => Icons.check_circle,
      AppointmentStatus.gelmedi => Icons.cancel,
      _ => null,
    };
    final ink = cancelled ? Palette.soluk : Palette.murekkep;
    final second = [
      hm.format(a.startsAt),
      if (a.kind != AppointmentKind.seans) a.kind.label,
      if (a.status != AppointmentStatus.planlandi) a.status.label,
    ].join(', ');
    return Semantics(
      button: true,
      label:
          '${view.displayName}, ${hm.format(a.startsAt)}, ${a.kind.label}, ${a.status.label}',
      child: ExcludeSemantics(
        child: Opacity(
          opacity: done ? 0.7 : 1,
          child: Container(
            height: height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: bar),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(7, 5, 6, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (icon != null) ...[
                              Icon(icon, size: 14, color: bar),
                              const SizedBox(width: 4),
                            ],
                            Expanded(
                              child: Text(
                                view.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                  decoration: cancelled
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (height >= 36)
                          Text(
                            second,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Palette.soluk,
                              fontFeatures: tabular,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------- Ay

class _MonthView extends StatelessWidget {
  const _MonthView({
    required this.month,
    required this.gridStart,
    required this.items,
    required this.onDayTap,
  });
  final DateTime month;
  final DateTime gridStart;
  final List<AppointmentView> items;
  final ValueChanged<DateTime> onDayTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final today = dateOnly(DateTime.now());
    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    shortWeekday.format(gridStart.add(Duration(days: i))),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Palette.soluk,
                    ),
                  ),
                ),
              ),
          ],
        ),
        Expanded(
          child: Column(
            children: [
              for (var w = 0; w < 6; w++)
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: _dayCell(
                            context,
                            cs,
                            today,
                            gridStart.add(Duration(days: w * 7 + i)),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayCell(
    BuildContext context,
    ColorScheme cs,
    DateTime today,
    DateTime d,
  ) {
    final dayItems = items
        .where(
          (v) =>
              dateOnly(v.appointment.startsAt) == d &&
              v.appointment.status != AppointmentStatus.iptal,
        )
        .toList();
    final inMonth = d.month == month.month;
    return InkWell(
      onTap: () => onDayTap(d),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          border: Border.all(color: Palette.cizgi, width: 0.5),
          color: d == today
              ? Palette.adacayi.withValues(alpha: 0.35)
              : inMonth
              ? null
              : cs.surfaceContainerLow,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            // Hücreye sığan satır sayısı kadar isim, gerisi "+n".
            // Dar hücrede (iPhone) isim yerine yalnızca randevu sayısı.
            if (box.maxWidth < 70) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _dayNumber(d, today, inMonth),
                  if (dayItems.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Palette.adacayi,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${dayItems.length}',
                        semanticsLabel: '${dayItems.length} randevu',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              );
            }
            final fit = ((box.maxHeight - 34) / 18).floor().clamp(0, 8);
            final shown = dayItems.take(fit).toList();
            final more = dayItems.length - shown.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _dayNumber(d, today, inMonth),
                for (final v in shown)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 5),
                          decoration: BoxDecoration(
                            color: _tileColors(v.appointment).$2,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${hm.format(v.appointment.startsAt)} ${v.displayName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontFeatures: tabular,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (more > 0)
                  Text(
                    '+$more',
                    style: TextStyle(fontSize: 11, color: cs.outline),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Önceki / Bugün / Sonraki düğmeleri tek parça.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.onPrev,
    required this.onToday,
    required this.onNext,
  });
  final VoidCallback onPrev;
  final VoidCallback onToday;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Palette.kagit,
      border: Border.all(color: Palette.cizgi),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Önceki',
          icon: const Icon(Icons.chevron_left),
          onPressed: onPrev,
        ),
        TextButton(
          onPressed: onToday,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          child: const Text('Bugün'),
        ),
        IconButton(
          tooltip: 'Sonraki',
          icon: const Icon(Icons.chevron_right),
          onPressed: onNext,
        ),
      ],
    ),
  );
}

Widget _dayNumber(DateTime d, DateTime today, bool inMonth) {
  final isToday = d == today;
  return Container(
    width: 26,
    height: 26,
    alignment: Alignment.center,
    decoration: isToday
        ? const BoxDecoration(color: Palette.yosun, shape: BoxShape.circle)
        : null,
    child: Text(
      '${d.day}',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: isToday
            ? Colors.white
            : inMonth
            ? Palette.murekkep
            : const Color(0xFFA3ADA4),
      ),
    ),
  );
}

/// Bugün sütununda şu anki saati gösteren bal sarısı çizgi.
class _NowLine extends StatelessWidget {
  const _NowLine();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Semantics(
      label: 'Şu an',
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: Palette.bal,
                shape: BoxShape.circle,
              ),
            ),
            Expanded(child: Container(height: 2, color: Palette.bal)),
          ],
        ),
      ),
    ),
  );
}
