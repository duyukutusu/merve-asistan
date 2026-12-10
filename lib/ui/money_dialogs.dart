import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'common.dart';

/// Güncel fiyat listesinden paket satışı.
Future<void> showSellPackage(BuildContext context, String childId) async {
  final db = DbScope.of(context);
  final prices = await db.watchPrices().first;
  if (!context.mounted) return;
  final kind = await showDialog<PriceKind>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('Paket sat'),
      children: [
        for (final k in [PriceKind.baslangicPaketi, PriceKind.onluProgram])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, k),
            child: ListTile(
              title: Text(k.label),
              trailing: Text(tl(prices[k] ?? k.defaultAmount)),
            ),
          ),
      ],
    ),
  );
  if (kind == null) return;
  await db.sellPackage(childId, kind);
  if (context.mounted) {
    toast(context, '${kind.label} eklendi. Ödemeyi "Ödeme al" ile kaydedin.');
  }
}

/// Ödeme kaydı: tutar, yöntem (nakit/IBAN/kart), zamanlama, tarih.
Future<void> showAddPayment(BuildContext context, String childId) {
  final db = DbScope.of(context);
  final amount = TextEditingController();
  final note = TextEditingController();
  var method = PaymentMethod.nakit;
  var timing = PaymentTiming.seansta;
  var date = DateTime.now();
  return showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: const Text('Ödeme al'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Tutar',
                  suffixText: '₺',
                ),
              ),
              const SizedBox(height: 12),
              const Text('Nasıl ödedi?'),
              Wrap(
                spacing: 6,
                children: [
                  for (final m in PaymentMethod.values)
                    ChoiceChip(
                      label: Text(m.label),
                      selected: method == m,
                      onSelected: (_) => setState(() => method = m),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('Ne zaman?'),
              Wrap(
                spacing: 6,
                children: [
                  for (final t in PaymentTiming.values)
                    ChoiceChip(
                      label: Text(t.label),
                      selected: timing == t,
                      onSelected: (_) => setState(() => timing = t),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.today),
                label: Text(dayMonthWeekday.format(date)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: c,
                    initialDate: date,
                    firstDate: DateTime(2024),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) setState(() => date = d);
                },
              ),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Not'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () async {
              final v = parseAmount(amount.text);
              if (v == null || v <= 0) return;
              await db.addPayment(
                childId: childId,
                amount: v,
                method: method,
                timing: timing,
                paidOn: date,
                note: note.text.trim(),
              );
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    ),
  );
}
