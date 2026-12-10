import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'common.dart';

/// Çakışma varsa sorar, onay gelirse taşır.
Future<void> moveWithCheck(
  BuildContext context,
  AppointmentView v,
  DateTime to,
) async {
  final db = DbScope.of(context);
  final a = v.appointment;
  if (to == a.startsAt) return;
  final clash = await db.overlapping(to, a.durationMin, ignoreId: a.id);
  if (!context.mounted) return;
  if (clash.isNotEmpty && !await _confirmClash(context, clash)) return;
  await db.moveAppointment(a.id, to);
  if (context.mounted) {
    toast(
      context,
      '${v.displayName}: ${dayMonthWeekday.format(to)} ${hm.format(to)}',
    );
  }
}

Future<bool> _confirmClash(
  BuildContext context,
  List<AppointmentView> clash,
) async {
  final names = clash
      .map((c) => '${hm.format(c.appointment.startsAt)} ${c.displayName}')
      .join(', ');
  return await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Bu saatte başka randevu var'),
          content: Text(names),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Yine de kaydet'),
            ),
          ],
        ),
      ) ??
      false;
}

Future<DateTime?> pickDateTime(BuildContext context, DateTime initial) async {
  final d = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2024),
    lastDate: DateTime(2035),
  );
  if (d == null || !context.mounted) return null;
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  if (t == null) return null;
  return DateTime(d.year, d.month, d.day, t.hour, t.minute);
}

/// Hızlı randevu: çocuk seç ya da yeni ailenin adını yaz, tür ve saat.
Future<void> showAddAppointment(
  BuildContext context, {
  required DateTime initial,
  String? childId,
}) {
  return showDialog(
    context: context,
    builder: (_) => DbScope(
      db: DbScope.of(context),
      child: _AddAppointmentDialog(initial: initial, childId: childId),
    ),
  );
}

class _AddAppointmentDialog extends StatefulWidget {
  const _AddAppointmentDialog({required this.initial, this.childId});
  final DateTime initial;
  final String? childId;

  @override
  State<_AddAppointmentDialog> createState() => _AddAppointmentDialogState();
}

class _AddAppointmentDialogState extends State<_AddAppointmentDialog> {
  late DateTime _start = widget.initial;
  AppointmentKind _kind = AppointmentKind.seans;
  late int _duration = _kind.defaultMinutes;
  ChildrenData? _child;
  String _freeName = '';
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return AlertDialog(
      title: const Text('Yeni randevu'),
      content: SizedBox(
        width: 380,
        child: StreamBuilder<List<ChildrenData>>(
          stream: db.watchChildren(),
          builder: (context, snap) {
            final kids = snap.data ?? const [];
            if (widget.childId != null && _child == null) {
              _child = kids.where((k) => k.id == widget.childId).firstOrNull;
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Autocomplete<ChildrenData>(
                  initialValue: TextEditingValue(text: _child?.fullName ?? ''),
                  displayStringForOption: (c) => c.fullName,
                  optionsBuilder: (v) {
                    final q = v.text.toLowerCase();
                    if (q.isEmpty) return const [];
                    return kids.where(
                      (k) => k.fullName.toLowerCase().contains(q),
                    );
                  },
                  onSelected: (c) => setState(() => _child = c),
                  fieldViewBuilder: (context, ctrl, focus, onSubmit) =>
                      TextField(
                        controller: ctrl,
                        focusNode: focus,
                        autofocus: widget.childId == null,
                        decoration: const InputDecoration(
                          labelText: 'Çocuk',
                          helperText: 'Kayıtlı değilse adını yazmanız yeterli',
                        ),
                        onChanged: (s) => setState(() {
                          _freeName = s;
                          if (_child != null && _child!.fullName != s) {
                            _child = null;
                          }
                        }),
                      ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<AppointmentKind>(
                  segments: [
                    for (final k in AppointmentKind.values)
                      ButtonSegment(value: k, label: Text(k.label)),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() {
                    _kind = s.first;
                    _duration = _kind.defaultMinutes;
                  }),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule),
                        label: Text(
                          '${dayMonthWeekday.format(_start)} ${hm.format(_start)}',
                        ),
                        onPressed: () async {
                          final t = await pickDateTime(context, _start);
                          if (t != null) setState(() => _start = t);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<int>(
                      value: _duration,
                      items: [
                        for (final m in {30, 40, 45, 50, 60, 90, _duration})
                          DropdownMenuItem(value: m, child: Text('$m dk')),
                      ],
                      onChanged: (m) => setState(() => _duration = m!),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _saving || (_child == null && _freeName.trim().isEmpty)
              ? null
              : () => _save(db),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }

  Future<void> _save(AppDatabase db) async {
    setState(() => _saving = true);
    final clash = await db.overlapping(_start, _duration);
    if (!mounted) return;
    if (clash.isNotEmpty && !await _confirmClash(context, clash)) {
      setState(() => _saving = false);
      return;
    }
    await db.addAppointment(
      childId: _child?.id,
      title: _child == null ? _freeName : '',
      kind: _kind,
      startsAt: _start,
      durationMin: _duration,
    );
    if (mounted) Navigator.pop(context);
  }
}

/// Randevuya dokununca: durum, taşı, sil.
Future<void> showAppointmentSheet(BuildContext context, AppointmentView v) {
  final db = DbScope.of(context);
  final a = v.appointment;
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (sheet) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(v.displayName, style: Theme.of(sheet).textTheme.titleLarge),
          Text(
            '${a.kind.label} · ${dayMonthWeekday.format(a.startsAt)} '
            '${hm.format(a.startsAt)}–${hm.format(v.endsAt)}',
          ),
          if (a.fee != null) Text('Ücret: ${tl(a.fee!)} (paket dışı)'),
          if (a.packageId != null) const Text('Paketten düştü'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in AppointmentStatus.values)
                ChoiceChip(
                  label: Text(s.label),
                  selected: a.status == s,
                  onSelected: (_) async {
                    await db.setAppointmentStatus(a.id, s);
                    if (sheet.mounted) Navigator.pop(sheet);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_calendar),
                label: const Text('Zamanı değiştir'),
                onPressed: () async {
                  final t = await pickDateTime(sheet, a.startsAt);
                  if (t == null || !context.mounted) return;
                  if (sheet.mounted) Navigator.pop(sheet);
                  await moveWithCheck(context, v, t);
                },
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: const Text('Sil'),
                onPressed: () async {
                  await db.deleteAppointment(a.id);
                  if (sheet.mounted) Navigator.pop(sheet);
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'İpucu: Takvimde randevuya basılı tutup sürükleyerek de taşıyabilirsiniz.',
            style: Theme.of(sheet).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}
