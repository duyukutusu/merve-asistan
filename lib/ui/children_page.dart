import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'appointment_dialogs.dart';
import 'common.dart';
import 'money_dialogs.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          decoration: const InputDecoration(
            hintText: 'Çocuk ara',
            prefixIcon: Icon(Icons.search),
            border: InputBorder.none,
          ),
          onChanged: (s) => setState(() => _query = s.toLowerCase()),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => showChildForm(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Yeni aile'),
      ),
      body: StreamBuilder<List<ChildrenData>>(
        stream: db.watchChildren(),
        builder: (context, snap) {
          final kids = (snap.data ?? const <ChildrenData>[])
              .where((k) => k.fullName.toLowerCase().contains(_query))
              .toList();
          if (snap.hasData && kids.isEmpty) {
            return const Center(child: Text('Henüz kayıt yok.'));
          }
          return StreamBuilder<Map<String, Account>>(
            stream: db.watchAccounts(),
            builder: (context, acc) => StreamBuilder(
              stream: db.watchDocumentStatuses(),
              builder: (context, docs) => ListView.separated(
                itemCount: kids.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final k = kids[i];
                  final a = acc.data?[k.id];
                  final missing = documentRowsFor(docs.data?[k.id])
                      .where((r) => r.isMissing)
                      .length;
                  return ListTile(
                    title: Text(k.fullName),
                    subtitle: Text(
                      [
                        k.code,
                        k.status.label,
                        if (a != null && a.sessionsLeft > 0)
                          '${a.sessionsLeft} seans kaldı',
                      ].join(' · '),
                    ),
                    trailing: Wrap(
                      spacing: 6,
                      children: [
                        if (missing > 0)
                          Chip(
                            avatar: const Icon(Icons.description, size: 16),
                            label: Text('$missing eksik'),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (a != null && a.balance > 0)
                          Chip(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .errorContainer,
                            label: Text(tl(a.balance)),
                            visualDensity: VisualDensity.compact,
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
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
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
        return Scaffold(
          appBar: AppBar(
            title: Text('${k.fullName} · ${k.code}'),
            actions: [
              IconButton(
                tooltip: 'Bilgileri düzenle',
                icon: const Icon(Icons.edit),
                onPressed: () => showChildForm(context, child: k),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                [
                  k.status.label,
                  if (k.guardianName.isNotEmpty) 'Veli: ${k.guardianName}',
                  if (k.guardianPhone.isNotEmpty) k.guardianPhone,
                  if (k.school.isNotEmpty) k.school,
                ].join(' · '),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.event),
                    label: const Text('Randevu ver'),
                    onPressed: () => showAddAppointment(
                      context,
                      initial: DateTime.now().add(const Duration(days: 1)),
                      childId: k.id,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.inventory_2),
                    label: const Text('Paket sat'),
                    onPressed: () => showSellPackage(context, k.id),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.payments),
                    label: const Text('Ödeme al'),
                    onPressed: () => showAddPayment(context, k.id),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _AccountSummary(childId: k.id),
              const SizedBox(height: 16),
              if (k.notes.isNotEmpty) _Section('Notlar', child: Text(k.notes)),
              _HealthSection(childId: k.id),
              _Section('Belgeler', child: DocumentChecklist(childId: k.id)),
              _Section('Paketler', child: _PackageList(childId: k.id)),
              _Section('Ödemeler', child: _PaymentList(childId: k.id)),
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
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        child,
      ],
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
            children: [for (final e in rows) Text('${e.key}: ${e.value}')],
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
        final cs = Theme.of(context).colorScheme;
        final text = a.balance > 0
            ? 'Borç: ${tl(a.balance)}'
            : a.balance < 0
            ? 'Fazla ödeme: ${tl(-a.balance)}'
            : 'Hesap kapalı';
        return Card(
          color: a.balance > 0 ? cs.errorContainer : cs.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '$text · Toplam ücret ${tl(a.charged)} · Ödenen ${tl(a.paid)}'
              '${a.sessionsLeft > 0 ? ' · Pakette ${a.sessionsLeft} seans' : ''}',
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
          '${row.kind.label}${row.kind.required ? '' : ' (isteğe bağlı)'}'
          '${done ? '' : ' · ${row.status.label}'}',
        ),
        backgroundColor: row.isMissing ? cs.errorContainer : null,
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
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(p.kind.label),
                subtitle: Text(dayMonth.format(p.purchasedOn)),
                trailing: Text(tl(p.price)),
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
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${tl(p.amount)} · ${p.method.label}'),
                subtitle: Text(
                  [
                    dayMonth.format(p.paidOn),
                    p.timing.label,
                    if (p.note.isNotEmpty) p.note,
                  ].join(' · '),
                ),
              ),
          ],
        );
      },
    );
  }
}
