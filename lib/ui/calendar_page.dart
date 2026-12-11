import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'appointment_dialogs.dart';
import 'common.dart';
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
    return '${dayMonth.format(_from)} – ${dayMonth.format(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Önceki',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _shift(-1),
          ),
          TextButton(
            onPressed: () => setState(() => _anchor = DateTime.now()),
            child: const Text('Bugün'),
          ),
          IconButton(
            tooltip: 'Sonraki',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _shift(1),
          ),
          if (_mode == _Mode.hafta)
            IconButton(
              tooltip: 'Haftayı yazdır',
              icon: const Icon(Icons.print_outlined),
              onPressed: () => printWeek(db, _from),
            ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<_Mode>(
              segments: const [
                ButtonSegment(value: _Mode.hafta, label: Text('Hafta')),
                ButtonSegment(value: _Mode.ay, label: Text('Ay')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => showAddAppointment(context, initial: _defaultSlot()),
        icon: const Icon(Icons.add),
        label: const Text('Randevu'),
      ),
      body: StreamBuilder<List<AppointmentView>>(
        stream: db.watchAppointments(_from, _to),
        builder: (context, snap) {
          final items = snap.data ?? const [];
          return _mode == _Mode.hafta
              ? _WeekView(start: _from, items: items)
              : _MonthView(
                  month: _anchor,
                  gridStart: _from,
                  items: items,
                  onDayTap: (d) => setState(() {
                    _anchor = d;
                    _mode = _Mode.hafta;
                  }),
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
        const hourCol = 48.0;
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
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            '${shortWeekday.format(d)} ${d.day}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: d == today ? FontWeight.bold : null,
                              color: d == today
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                          ),
                        ),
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
            top: (h - _firstHour) * 60 * _pxPerMin,
            right: 6,
            child: Text(
              '${h.toString().padLeft(2, '0')}:00',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
      ],
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({required this.day, required this.items});
  final DateTime day;
  final List<AppointmentView> items;

  DateTime _timeAt(double dy) {
    final minutes = (dy / _pxPerMin / _snapMin).floor() * _snapMin;
    final clamped = minutes.clamp(0, (_lastHour - _firstHour) * 60 - _snapMin);
    return day.add(Duration(hours: _firstHour, minutes: clamped));
  }

  @override
  Widget build(BuildContext context) {
    final lines = Theme.of(context).dividerColor.withValues(alpha: 0.4);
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
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.06)
                : null,
            border: Border(left: BorderSide(color: lines)),
          ),
          child: Stack(
            children: [
              for (var h = _firstHour; h < _lastHour; h++)
                Positioned(
                  top: (h - _firstHour) * 60 * _pxPerMin,
                  left: 0,
                  right: 0,
                  child: Divider(height: 1, color: lines),
                ),
              for (final v in items) _positioned(context, v),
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

Color appointmentColor(BuildContext context, Appointment a) {
  final cs = Theme.of(context).colorScheme;
  switch (a.status) {
    case AppointmentStatus.iptal:
      return cs.surfaceContainerHighest;
    case AppointmentStatus.gelmedi:
      return cs.errorContainer;
    case AppointmentStatus.yapildi:
      return cs.secondaryContainer;
    case AppointmentStatus.planlandi:
      return a.kind == AppointmentKind.degerlendirme
          ? cs.tertiaryContainer
          : cs.primaryContainer;
  }
}

class _AppointmentTile extends StatelessWidget {
  const _AppointmentTile({required this.view, required this.height});
  final AppointmentView view;
  final double height;

  @override
  Widget build(BuildContext context) {
    final a = view.appointment;
    final struck = a.status == AppointmentStatus.iptal;
    return Semantics(
      button: true,
      label:
          '${view.displayName}, ${hm.format(a.startsAt)}, ${a.kind.label}, ${a.status.label}',
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: appointmentColor(context, a),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '${_statusMark(a.status)}${hm.format(a.startsAt)} ${view.displayName}'
          '${a.kind == AppointmentKind.seans ? '' : ' · ${a.kind.label}'}',
          maxLines: height > 40 ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            decoration: struck ? TextDecoration.lineThrough : null,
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
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    shortWeekday.format(gridStart.add(Duration(days: i))),
                    textAlign: TextAlign.center,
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
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          border: Border.all(color: cs.outlineVariant, width: 0.5),
          color: inMonth ? null : cs.surfaceContainerLow,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            // Hücreye sığan satır sayısı kadar isim, gerisi "+n".
            // Dar hücrede (iPhone) isim yerine yalnızca randevu sayısı.
            if (box.maxWidth < 70) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${d.day}',
                    style: TextStyle(
                      fontWeight: d == today ? FontWeight.bold : null,
                      color: d == today
                          ? cs.primary
                          : (inMonth ? null : cs.outline),
                    ),
                  ),
                  if (dayItems.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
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
            final fit = ((box.maxHeight - 22) / 16).floor().clamp(0, 8);
            final shown = dayItems.take(fit).toList();
            final more = dayItems.length - shown.length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${d.day}',
                  style: TextStyle(
                    fontWeight: d == today ? FontWeight.bold : null,
                    color: d == today
                        ? cs.primary
                        : inMonth
                        ? null
                        : cs.outline,
                  ),
                ),
                for (final v in shown)
                  Text(
                    '${hm.format(v.appointment.startsAt)} ${v.displayName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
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

String _statusMark(AppointmentStatus s) => switch (s) {
  AppointmentStatus.yapildi => '✓ ',
  AppointmentStatus.gelmedi => '✗ ',
  _ => '',
};
