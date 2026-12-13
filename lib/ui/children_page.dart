import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'appointment_dialogs.dart';
import 'common.dart';
import 'money_dialogs.dart';
import 'theme.dart';

class ChildrenPage extends StatefulWidget {
  const ChildrenPage({super.key});

  @override
  State<ChildrenPage> createState() => _ChildrenPageState();
}

class _ChildrenPageState extends State<ChildrenPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final search = SizedBox(
      width: narrow ? double.infinity : 280,
      child: TextField(
        decoration: const InputDecoration(
          hintText: 'Çocuk ara',
          prefixIcon: Icon(Icons.search),
          isDense: true,
        ),
        onChanged: (s) => setState(() => _query = s.toLowerCase()),
      ),
    );
    return Scaffold(
      floatingActionButton: narrow
          ? FloatingActionButton.extended(
              heroTag: null,
              onPressed: () => showChildForm(context),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Yeni aile'),
            )
          : null,
      body: StreamBuilder<List<ChildrenData>>(
        stream: db.watchChildren(),
        builder: (context, snap) {
          final all = snap.data ?? const <ChildrenData>[];
          final kids = all
              .where((k) => k.fullName.toLowerCase().contains(_query))
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: 'Çocuklar',
                subtitle: snap.hasData ? '${all.length} kayıt' : null,
                actions: [
                  search,
                  if (!narrow)
                    FilledButton.icon(
                      onPressed: () => showChildForm(context),
                      icon: const Icon(Icons.person_add_alt),
                      label: const Text('Yeni aile'),
                    ),
                ],
              ),
              Expanded(
                child: snap.hasData && kids.isEmpty
                    ? Center(
                        child: Text(
                          all.isEmpty
                              ? 'Henüz kayıt yok. "Yeni aile" ile ekleyin.'
                              : 'Bu adla kayıt yok.',
                        ),
                      )
                    : _ChildList(kids: kids),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ChildList extends StatelessWidget {
  const _ChildList({required this.kids});
  final List<ChildrenData> kids;

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return StreamBuilder<Map<String, Account>>(
      stream: db.watchAccounts(),
      builder: (context, acc) => StreamBuilder(
        stream: db.watchDocumentStatuses(),
        builder: (context, docs) => ListView(
          padding: pagePadding(context),
          children: [
            Panel(
              child: Column(
                children: [
                  for (var i = 0; i < kids.length; i++) ...[
                    if (i > 0) const Divider(indent: 76),
                    _childRow(
                      context,
                      kids[i],
                      acc.data?[kids[i].id],
                      documentRowsFor(docs.data?[kids[i].id])
                          .where((r) => r.isMissing)
                          .length,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _childRow(
    BuildContext context,
    ChildrenData k,
    Account? a,
    int missing,
  ) {
    final tags = [
      if (missing > 0)
        Tag(
          '$missing eksik',
          icon: Icons.description_outlined,
          color: Palette.gul,
          background: Palette.gulAcik,
        ),
      if (a != null && a.balance > 0)
        Tag(tl(a.balance), color: Palette.gul, background: Palette.gulAcik),
    ];
    final info = Text(
      [
        k.status.label,
        if (a != null && a.sessionsLeft > 0) '${a.sessionsLeft} seans kaldı',
      ].join(', '),
    );
    // iPhone'da etiketler adın altına iner, ad sıkışmasın.
    final narrow = MediaQuery.sizeOf(context).width < 700;
    return ListTile(
      leading: Initials(k.fullName),
      title: Text(k.fullName),
      subtitle: narrow && tags.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: tags),
              ],
            )
          : info,
      trailing: narrow ? null : Wrap(spacing: 6, children: tags),
      onTap: () => openChild(context, k.id),
    );
  }
}

/// Çocuk kartını açar.
void openChild(BuildContext context, String id) {
  final db = DbScope.of(context);
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => DbScope(
        db: db,
        child: ChildDetailPage(childId: id),
      ),
    ),
  );
}

/// Yeni aile ya da düzenleme formu.
Future<void> showChildForm(BuildContext context, {ChildrenData? child}) {
  final db = DbScope.of(context);
  final name = TextEditingController(text: child?.fullName);
  final guardian = TextEditingController(text: child?.guardianName);
  final phone = TextEditingController(text: child?.guardianPhone);
  final school = TextEditingController(text: child?.school);
  var status = child?.status ?? ChildStatus.aday;
  return showDialog(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text(child == null ? 'Yeni aile' : child.fullName),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Çocuğun adı soyadı',
                ),
              ),
              TextField(
                controller: guardian,
                decoration: const InputDecoration(labelText: 'Veli adı'),
              ),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Veli telefonu'),
              ),
              TextField(
                controller: school,
                decoration: const InputDecoration(
                  labelText: 'Okul / kreş (varsa)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ChildStatus>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Durum'),
                items: [
                  for (final s in ChildStatus.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (s) => setState(() => status = s!),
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
              if (name.text.trim().isEmpty) return;
              if (child == null) {
                await db.addChild(
                  fullName: name.text,
                  status: status,
                  guardianName: guardian.text,
                  guardianPhone: phone.text,
                  school: school.text,
                );
              } else {
                await db.updateChild(
                  child.copyWith(
                    fullName: name.text.trim(),
                    status: status,
                    guardianName: guardian.text.trim(),
                    guardianPhone: phone.text.trim(),
                    school: school.text.trim(),
                  ),
                );
              }
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Kaydet'),
          ),
        ],
      ),
    ),
  );
}

/// Çocuk kartı: bilgiler, belgeler, paketler, ödemeler.
class ChildDetailPage extends StatelessWidget {
  const ChildDetailPage({super.key, required this.childId});
  final String childId;

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return StreamBuilder<List<ChildrenData>>(
      stream: db.watchChildren(),
      builder: (context, snap) {
        final k = snap.data?.where((c) => c.id == childId).firstOrNull;
        if (k == null) return const Scaffold();
        final wide = MediaQuery.sizeOf(context).width >= 1000;
        final left = [
          _AccountSummary(childId: k.id),
          _Section('Belgeler', child: DocumentChecklist(childId: k.id)),
          if (k.notes.isNotEmpty) _Section('Notlar', child: Text(k.notes)),
          _HealthSection(childId: k.id),
        ];
        final right = [
          _Section('Paketler', child: _PackageList(childId: k.id)),
          _Section('Ödemeler', child: _PaymentList(childId: k.id)),
        ];
        return Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                leading: IconButton(
                  tooltip: 'Geri',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.maybePop(context),
                ),
                title: k.fullName,
                subtitle: [
                  k.status.label,
                  if (k.guardianName.isNotEmpty) 'Veli: ${k.guardianName}',
                  if (k.guardianPhone.isNotEmpty) k.guardianPhone,
                  if (k.school.isNotEmpty) k.school,
                ].join(', '),
                actions: [
                  FilledButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: const Text('Randevu ver'),
                    onPressed: () => showAddAppointment(
                      context,
                      initial: DateTime.now().add(const Duration(days: 1)),
                      childId: k.id,
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('Ödeme al'),
                    onPressed: () => showAddPayment(context, k.id),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('Paket sat'),
                    onPressed: () => showSellPackage(context, k.id),
                  ),
                  IconButton(
                    tooltip: 'Bilgileri düzenle',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => showChildForm(context, child: k),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: pagePadding(context),
                  children: wide
                      ? [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: Column(children: left)),
                              const SizedBox(width: 20),
                              Expanded(child: Column(children: right)),
                            ],
                          ),
                        ]
                      : [...left, ...right],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

/// Sağlık bilgileri (portaldan gelir); kayıt yoksa hiç görünmez.
class _HealthSection extends StatelessWidget {
  const _HealthSection({required this.childId});
  final String childId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ChildHealthData?>(
      stream: DbScope.of(context).watchHealth(childId),
      builder: (context, snap) {
        final h = snap.data;
        if (h == null) return const SizedBox.shrink();
        final rows = {
          'Öykü': h.medicalHistory,
          'Alerjiler': h.allergies,
          'İlaçlar': h.medications,
          'Yönlendiren hekim': h.referringMd,
          'Değerlendirme özeti': h.assessmentSummary,
        }.entries.where((e) => e.value.isNotEmpty);
        return _Section(
          'Sağlık',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final e in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.key, style: Theme.of(context).textTheme.bodySmall),
                      Text(e.value),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AccountSummary extends StatelessWidget {
  const _AccountSummary({required this.childId});
  final String childId;

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return StreamBuilder<Map<String, Account>>(
      stream: db.watchAccounts(),
      builder: (context, snap) {
        final a = snap.data?[childId];
        if (a == null) return const SizedBox.shrink();
        final (label, amount, color) = a.balance > 0
            ? ('Borç', tl(a.balance), Palette.gul)
            : a.balance < 0
            ? ('Fazla ödeme', tl(-a.balance), Palette.yosun)
            : ('Hesap kapalı', tl(0), Palette.yosun);
        final t = Theme.of(context).textTheme;
        Widget stat(String l, String v) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l, style: t.bodySmall),
              const SizedBox(height: 2),
              Text(v, style: t.titleSmall?.copyWith(fontFeatures: tabular)),
            ],
          ),
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Panel(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: t.bodyMedium?.copyWith(color: color)),
                Text(
                  amount,
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: color,
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    stat('Toplam ücret', tl(a.charged)),
                    stat('Ödenen', tl(a.paid)),
                    stat('Pakette kalan', '${a.sessionsLeft} seans'),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Bir çocuğun belge listesi; dokununca durum değişir.
class DocumentChecklist extends StatelessWidget {
  const DocumentChecklist({super.key, required this.childId});
  final String childId;

  @override
  Widget build(BuildContext context) {
    final db = DbScope.of(context);
    return StreamBuilder(
      stream: db.watchDocumentStatuses(),
      builder: (context, snap) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final r in documentRowsFor(snap.data?[childId]))
            DocumentChip(childId: childId, row: r),
        ],
      ),
    );
  }
}

class DocumentChip extends StatelessWidget {
  const DocumentChip({super.key, required this.childId, required this.row});
  final String childId;
  final DocumentRow row;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final done = row.status == DocumentStatus.tamamlandi;
    return PopupMenuButton<DocumentStatus>(
      tooltip: '${row.kind.label}: ${row.status.label}',
      onSelected: (s) =>
          DbScope.of(context).setDocumentStatus(childId, row.kind, s),
      itemBuilder: (_) => [
        for (final s in DocumentStatus.values)
          CheckedPopupMenuItem(
            value: s,
            checked: s == row.status,
            child: Text(s.label),
          ),
      ],
      child: Chip(
        avatar: Icon(
          done ? Icons.check_circle : Icons.radio_button_unchecked,
          size: 18,
          color: done ? cs.primary : (row.isMissing ? cs.error : cs.outline),
        ),
        label: Text(
          done
              ? row.kind.label
              : !row.kind.required && row.status == DocumentStatus.eksik
              // iPhone'da sığmaz; isteğe bağlı olduğu beyaz zeminden belli.
              ? (MediaQuery.sizeOf(context).width < 700
                    ? row.kind.label
                    : '${row.kind.label} (isteğe bağlı)')
              : '${row.kind.label}: ${row.status.label.toLowerCase()}',
        ),
        backgroundColor: row.isMissing ? cs.errorContainer : null,
        side: row.isMissing ? BorderSide.none : null,
      ),
    );
  }
}

class _PackageList extends StatelessWidget {
  const _PackageList({required this.childId});
  final String childId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Package>>(
      stream: DbScope.of(context).watchPackages(childId),
      builder: (context, snap) {
        final list = snap.data ?? const [];
        if (list.isEmpty) return const Text('Paket yok (seans başı ücret).');
        return Column(
          children: [
            for (final p in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.kind.label),
                subtitle: Text(dayMonth.format(p.purchasedOn)),
                trailing: Text(
                  tl(p.price),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabular,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PaymentList extends StatelessWidget {
  const _PaymentList({required this.childId});
  final String childId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Payment>>(
      stream: DbScope.of(context).watchPayments(childId),
      builder: (context, snap) {
        final list = snap.data ?? const [];
        if (list.isEmpty) return const Text('Ödeme kaydı yok.');
        return Column(
          children: [
            for (final p in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(dayMonth.format(p.paidOn)),
                subtitle: Text(
                  [
                    p.method.label,
                    p.timing.label,
                    if (p.note.isNotEmpty) p.note,
                  ].join(', '),
                ),
                trailing: Text(
                  tl(p.amount),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabular,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
