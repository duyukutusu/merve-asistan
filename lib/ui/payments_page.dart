import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import 'children_page.dart';
import 'common.dart';
import 'money_dialogs.dart';
import 'theme.dart';

/// Borçlu aileler, en yüksek borç üstte.
class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return Scaffold(
      body: StreamBuilder<List<ChildrenData>>(
        stream: db.watchChildren(),
        builder: (context, kidsSnap) => StreamBuilder<Map<String, Account>>(
          stream: db.watchAccounts(),
          builder: (context, accSnap) {
            final acc = accSnap.data ?? const <String, Account>{};
            final debtors =
                (kidsSnap.data ?? const <ChildrenData>[])
                    .where((k) => (acc[k.id]?.balance ?? 0) > 0)
                    .toList()
                  ..sort(
                    (a, b) => acc[b.id]!.balance.compareTo(acc[a.id]!.balance),
                  );
            final total = debtors.fold<int>(
              0,
              (s, k) => s + acc[k.id]!.balance,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PageHeader(title: 'Ödemeler'),
                Expanded(
                  child: accSnap.hasData && debtors.isEmpty
                      ? const Center(child: Text('Borcu olan aile yok.'))
                      : ListView(
                          padding: pagePadding(context),
                          children: [
                            Panel(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Bekleyen alacak',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium,
                                  ),
                                  Text(
                                    tl(total),
                                    style: const TextStyle(
                                      fontSize: 40,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.8,
                                      color: Palette.gul,
                                      fontFeatures: tabular,
                                    ),
                                  ),
                                  Text(
                                    '${debtors.length} aile, en yüksek borç '
                                    'üstte',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Panel(
                              child: Column(
                                children: [
                                  for (var i = 0; i < debtors.length; i++) ...[
                                    if (i > 0) const Divider(indent: 76),
                                    _row(
                                      context,
                                      debtors[i],
                                      acc[debtors[i].id]!.balance,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _row(BuildContext context, ChildrenData k, int balance) => ListTile(
    leading: Initials(k.fullName),
    title: Text(k.fullName),
    subtitle: k.guardianName.isEmpty ? null : Text('Veli: ${k.guardianName}'),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          tl(balance),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Palette.gul,
            fontFeatures: tabular,
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Ödeme al',
          icon: const Icon(Icons.add_card),
          color: Palette.yosun,
          onPressed: () => showAddPayment(context, k.id),
        ),
      ],
    ),
    onTap: () => openChild(context, k.id),
  );
}
