import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import 'children_page.dart';
import 'common.dart';
import 'money_dialogs.dart';

/// Borçlu aileler, en yüksek borç üstte.
class PaymentsPage extends StatelessWidget {
  const PaymentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Ödemeler')),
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
            if (accSnap.hasData && debtors.isEmpty) {
              return const Center(child: Text('Borcu olan aile yok.'));
            }
            return ListView(
              children: [
                ListTile(
                  title: Text(
                    '${debtors.length} ailede toplam ${tl(total)} alacak',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final k in debtors)
                  ListTile(
                    title: Text(k.fullName),
                    subtitle: Text(
                      k.guardianName.isEmpty
                          ? k.code
                          : '${k.code} · ${k.guardianName}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(tl(acc[k.id]!.balance)),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Ödeme al',
                          icon: const Icon(Icons.add_card),
                          onPressed: () => showAddPayment(context, k.id),
                        ),
                      ],
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DbScope(
                          db: db,
                          child: ChildDetailPage(childId: k.id),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
