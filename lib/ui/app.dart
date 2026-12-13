import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/portal_import.dart';
import 'calendar_page.dart';
import 'children_page.dart';
import 'common.dart';
import 'documents_page.dart';
import 'payments_page.dart';
import 'portal_sync.dart';
import 'settings_page.dart';
import 'theme.dart';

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
        theme: buildTheme(),
        home: const Shell(),
      ),
    );
  }
}

class _Dest {
  const _Dest(this.label, this.icon, this.selectedIcon, this.page);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}

const _dests = [
  _Dest(
    'Takvim',
    Icons.calendar_month_outlined,
    Icons.calendar_month,
    CalendarPage(),
  ),
  _Dest(
    'Çocuklar',
    Icons.child_care_outlined,
    Icons.child_care,
    ChildrenPage(),
  ),
  _Dest(
    'Belgeler',
    Icons.description_outlined,
    Icons.description,
    DocumentsPage(),
  ),
  _Dest(
    'Ödemeler',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet,
    PaymentsPage(),
  ),
  _Dest('Ayarlar', Icons.settings_outlined, Icons.settings, SettingsPage()),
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
            _Sidebar(
              index: _index,
              onSelect: (i) => setState(() => _index = i),
            ),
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
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      width: 236,
      decoration: const BoxDecoration(
        color: Palette.kagit,
        border: Border(right: BorderSide(color: Palette.cizgi)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 28),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Palette.yosun,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.extension,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Merve Asistan', style: t.titleSmall),
                          Text('Duyu Kutusu', style: t.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < _dests.length; i++)
                _SideItem(
                  dest: _dests[i],
                  selected: i == index,
                  onTap: () => onSelect(i),
                ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () => syncFromPortal(context),
                icon: const Icon(Icons.sync, size: 20),
                label: const Text('Portaldan eşitle'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });
  final _Dest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Palette.yosun : Palette.soluk;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? Palette.adacayi : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              height: 52,
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  Icon(selected ? dest.selectedIcon : dest.icon, color: color),
                  const SizedBox(width: 14),
                  Text(
                    dest.label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Palette.murekkep : Palette.soluk,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
