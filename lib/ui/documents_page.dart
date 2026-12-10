import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'children_page.dart';
import 'common.dart';

/// Tüm ailelerin belge kontrol listesi. Varsayılan olarak yalnızca eksiği
/// olanları gösterir.
class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key});

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  bool _onlyMissing = true;

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Belgeler'),
        actions: [
          FilterChip(
            label: const Text('Yalnızca eksikler'),
            selected: _onlyMissing,
            onSelected: (v) => setState(() => _onlyMissing = v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: StreamBuilder<List<ChildrenData>>(
        stream: db.watchChildren(),
        builder: (context, kidsSnap) => StreamBuilder(
          stream: db.watchDocumentStatuses(),
          builder: (context, docsSnap) {
            final kids = (kidsSnap.data ?? const <ChildrenData>[])
                .where((k) => k.status != ChildStatus.tamamladi)
                .map((k) => (k, documentRowsFor(docsSnap.data?[k.id])))
                .where((e) => !_onlyMissing || e.$2.any((r) => r.isMissing))
                .toList();
            if (kidsSnap.hasData && kids.isEmpty) {
              return Center(
                child: Text(
                  _onlyMissing
                      ? 'Eksik belgesi olan aile yok.'
                      : 'Henüz kayıt yok.',
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: kids.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, i) {
                final (k, rows) = kids[i];
                final shown = _onlyMissing
                    ? rows.where((r) => r.isMissing)
                    : rows;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${k.fullName} · ${k.code}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final r in shown)
                          DocumentChip(childId: k.id, row: r),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
