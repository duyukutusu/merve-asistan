import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import '../data/portal_import.dart';
import 'assistant_page.dart';
import 'common.dart';
import 'portal_sync.dart';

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
          const Divider(),
          ListTile(
            leading: const Icon(Icons.key),
            title: const Text('Claude API anahtarı'),
            subtitle: const Text(
              'Asistan için gerekli; cihazın güvenli deposunda saklanır',
            ),
            onTap: () => showApiKeyDialog(context),
          ),
          const Divider(),
          const PortalSection(),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Veli portalından içe aktar'),
            subtitle: const Text('Portaldan elle indirilen dosyayı seç'),
            onTap: () => _importPortal(context),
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

/// Dosyayı seçtirir, önizleme gösterir, onay gelirse aktarır.
Future<void> _importPortal(BuildContext context) async {
  final db = DbScope.of(context);
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Portal dışa aktarımı',
        extensions: ['json', 'csv'],
        uniformTypeIdentifiers: [
          'public.json',
          'public.comma-separated-values-text',
        ],
      ),
    ],
  );
  if (file == null) return;
  final PortalExport data;
  try {
    data = PortalExport.parse(await file.readAsString());
  } on FormatException catch (e) {
    if (context.mounted) toast(context, e.message);
    return;
  }
  final preview = await db.importPortal(data, apply: false);
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Veli portalından içe aktar'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${preview.childrenAdded} yeni çocuk, '
              '${preview.appointmentsAdded} randevu, '
              '${preview.paymentsAdded} ödeme, '
              '${preview.healthAdded} sağlık kaydı gelecek.',
            ),
            if (preview.childrenExisting > 0)
              Text(
                '${preview.childrenExisting} çocuk zaten var, '
                'bilgilerine dokunulmayacak.',
              ),
            if (preview.nameClashes.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Bu adlarla elle girilmiş kayıt var; aktarınca iki kez '
                'görünecekler. Elle girileni sonra silebilirsin:',
              ),
              for (final n in preview.nameClashes) Text('• $n'),
            ],
            if (preview.problems.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Aktarılamaz, önce portalda düzeltilmeli:',
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
              for (final p in preview.problems) Text('• $p'),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: preview.problems.isEmpty
              ? () => Navigator.pop(c, true)
              : null,
          child: const Text('Aktar'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  final r = await db.importPortal(data, apply: true);
  if (!context.mounted) return;
  toast(
    context,
    r.applied
        ? '${r.childrenAdded} çocuk aktarıldı. İndirdiğin dosyada sağlık '
              'bilgisi var, şimdi silebilirsin.'
        : 'Aktarılamadı: ${r.problems.join('; ')}',
  );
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
