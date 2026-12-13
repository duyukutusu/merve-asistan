import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/portal_import.dart';
import 'assistant_page.dart';
import 'calendar_page.dart';
import 'children_page.dart';
import 'common.dart';
import 'documents_page.dart';
import 'payments_page.dart';
import 'portal_sync.dart';
import 'settings_page.dart';

class MerveAsistanApp extends StatelessWidget {
  const MerveAsistanApp({super.key, required this.db});
  final AppDatabase db;

  @override
  Widget build(BuildContext context) {
    return DbScope(
      db: db,
      child: MaterialApp(
        title: 'Merve Asistan',
        debugShowCheckedModeBanner: false,
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4A6B4A)),
          visualDensity: VisualDensity.compact,
        ),
        home: const Shell(),
      ),
    );
  }
}

class _Dest {
  const _Dest(this.label, this.icon, this.page);
  final String label;
  final IconData icon;
  final Widget page;
}

const _dests = [
  _Dest('Asistan', Icons.mic, AssistantPage()),
  _Dest('Takvim', Icons.calendar_month, CalendarPage()),
  _Dest('Çocuklar', Icons.child_care, ChildrenPage()),
  _Dest('Belgeler', Icons.fact_check, DocumentsPage()),
  _Dest('Ödemeler', Icons.payments, PaymentsPage()),
  _Dest('Ayarlar', Icons.settings, SettingsPage()),
];

/// Geniş ekranda (Mac) yan menü, dar ekranda (iPhone) alt menü.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await DbScope.of(context).portalSyncOnStart() && mounted) {
        await syncFromPortal(context, quiet: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final body = IndexedStack(
      index: _index,
      children: [for (final d in _dests) d.page],
    );
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              labelType: NavigationRailLabelType.all,
              trailing: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: IconButton(
                  icon: const Icon(Icons.sync),
                  tooltip: 'Portaldan eşitle',
                  onPressed: () => syncFromPortal(context),
                ),
              ),
              destinations: [
                for (final d in _dests)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    label: Text(d.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final d in _dests)
            NavigationDestination(icon: Icon(d.icon), label: d.label),
        ],
      ),
    );
  }
}
