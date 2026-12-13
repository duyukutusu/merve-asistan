import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'common.dart';
import 'portal_sync.dart';
import 'theme.dart';

/// Fiyat listesi ve kurallar. Fiyat değişikliği yalnızca bundan sonra
/// satılan paketleri ve yazılan seans ücretlerini etkiler.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'Ayarlar'),
          Expanded(
            child: ListView(
              padding: pagePadding(context),
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SettingsGroup(
                          title: 'Fiyatlar',
                          note:
                              'Zam yalnızca bundan sonra satılan paketleri '
                              'etkiler.',
                          children: [
                            StreamBuilder<Map<PriceKind, int>>(
                              stream: db.watchPrices(),
                              builder: (context, snap) => Column(
                                children: [
                                  for (final k in PriceKind.values)
                                    ListTile(
                                      title: Text(k.label),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            tl(
                                              snap.data?[k] ?? k.defaultAmount,
                                            ),
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                              fontFeatures: tabular,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.chevron_right,
                                            color: Palette.soluk,
                                          ),
                                        ],
                                      ),
                                      onTap: () =>
                                          _editPrice(context, k, snap.data?[k]),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        SettingsGroup(
                          title: 'Seanslar',
                          children: [
                            FutureBuilder<bool>(
                              future: db.deductNoShow(),
                              builder: (context, snap) =>
                                  _NoShowSwitch(initial: snap.data ?? false),
                            ),
                          ],
                        ),
                        const SettingsGroup(
                          title: 'Veli portalı',
                          children: [PortalSection()],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editPrice(BuildContext context, PriceKind k, int? current) {
    final db = DbScope.of(context);
    final ctrl = TextEditingController(text: '${current ?? k.defaultAmount}');
    return showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(k.label),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            suffixText: '₺',
            helperText: 'Eski paketlerin fiyatı değişmez.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () async {
              final v = parseAmount(ctrl.text);
              if (v == null || v < 0) return;
              await db.setPrice(k, v);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }
}

class _NoShowSwitch extends StatefulWidget {
  const _NoShowSwitch({required this.initial});
  final bool initial;

  @override
  State<_NoShowSwitch> createState() => _NoShowSwitchState();
}

class _NoShowSwitchState extends State<_NoShowSwitch> {
  late bool _on = widget.initial;

  @override
  void didUpdateWidget(_NoShowSwitch old) {
    super.didUpdateWidget(old);
    if (old.initial != widget.initial) _on = widget.initial;
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: const Text('Gelinmeyen seans paketten düşsün'),
    subtitle: const Text(
      'Kapalıyken "Gelmedi" işaretlenen seans ücretlendirilmez.',
    ),
    value: _on,
    onChanged: (v) async {
      setState(() => _on = v);
      await DbScope.of(context).setDeductNoShow(v);
    },
  );
}

/// Ayarlar'da başlıklı beyaz grup.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.title,
    required this.children,
    this.note,
  });
  final String title;
  final String? note;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(title, style: t.titleMedium),
          ),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 8),
              child: Text(note!, style: t.bodySmall),
            ),
        ],
      ),
    );
  }
}
