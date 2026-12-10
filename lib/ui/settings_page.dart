import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'common.dart';

/// Fiyat listesi ve kurallar. Fiyat değişikliği yalnızca bundan sonra
/// satılan paketleri ve yazılan seans ücretlerini etkiler.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        children: [
          const ListTile(title: Text('Fiyatlar'), dense: true),
          StreamBuilder<Map<PriceKind, int>>(
            stream: db.watchPrices(),
            builder: (context, snap) => Column(
              children: [
                for (final k in PriceKind.values)
                  ListTile(
                    title: Text(k.label),
                    trailing: Text(tl(snap.data?[k] ?? k.defaultAmount)),
                    onTap: () => _editPrice(context, k, snap.data?[k]),
                  ),
              ],
            ),
          ),
          const Divider(),
          FutureBuilder<bool>(
            future: db.deductNoShow(),
            builder: (context, snap) =>
                _NoShowSwitch(initial: snap.data ?? false),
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
