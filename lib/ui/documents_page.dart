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
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Belgeler',
                  subtitle: kidsSnap.hasData
                      ? (_onlyMissing
                            ? '${kids.length} ailenin eksik belgesi var'
                            : '${kids.length} aile')
                      : null,
                  actions: [
                    FilterChip(
                      label: const Text('Yalnızca eksikler'),
                      selected: _onlyMissing,
                      onSelected: (v) => setState(() => _onlyMissing = v),
                    ),
                  ],
                ),
                Expanded(
                  child: kidsSnap.hasData && kids.isEmpty
                      ? Center(
                          child: Text(
                            _onlyMissing
                                ? 'Eksik belgesi olan aile yok.'
                                : 'Henüz kayıt yok.',
                          ),
                        )
                      : ListView.separated(
                          padding: pagePadding(context),
                          itemCount: kids.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final (k, rows) = kids[i];
                            final shown = _onlyMissing
                                ? rows.where((r) => r.isMissing)
                                : rows;
                            return Panel(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Initials(k.fullName, size: 36),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        InkWell(
                                          onTap: () => openChild(context, k.id),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                            child: Text(
                                              k.fullName,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            for (final r in shown)
                                              DocumentChip(
                                                childId: k.id,
                                                row: r,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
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
