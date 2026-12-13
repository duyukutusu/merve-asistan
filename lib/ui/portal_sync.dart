import 'package:material_ui/material_ui.dart';

import '../data/portal_client.dart';
import '../data/portal_import.dart';
import 'common.dart';

final portal = PortalClient();
var _busy = false;

/// Portaldan indirir ve uygulamayı portalla aynı yapar. [quiet] açılıştaki
/// eşitleme içindir: giriş yapılmamışsa hiçbir şey sormaz.
Future<void> syncFromPortal(BuildContext context, {bool quiet = false}) async {
  if (_busy) return;
  final db = DbScope.of(context);
  if (await portal.signedInEmail() == null) {
    if (quiet || !context.mounted || !await showPortalSignIn(context)) return;
  }
  _busy = true;
  if (!quiet && context.mounted) toast(context, 'Portaldan eşitleniyor…');
  try {
    final data = await portal.download();
    final r = await db.importPortal(data, apply: true, mirror: true);
    if (r.applied) await db.setPortalLastSync(DateTime.now());
    if (!context.mounted) return;
    final notes = [...r.problems, ...r.nameClashes.map(_clash), ...r.warnings];
    if (r.applied && (quiet || notes.isEmpty)) {
      toast(context, _summary(r));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Portaldan eşitle'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (r.applied)
                Text(_summary(r))
              else
                Text(
                  'Eşitlenmedi, uygulamada hiçbir şey değişmedi. '
                  'Önce portalda düzeltilmeli:',
                  style: TextStyle(color: Theme.of(c).colorScheme.error),
                ),
              if (r.applied) ...[
                const SizedBox(height: 12),
                const Text(
                  'Bilgi için (uygulamada satılan paket ya da elle girilen '
                  'kayıt farkı olabilir):',
                ),
              ],
              for (final n in notes) Text('• $n'),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  } on PortalError catch (e) {
    if (context.mounted) toast(context, e.message);
  } finally {
    _busy = false;
  }
}

String _clash(String name) =>
    '$name: aynı adla elle girilmiş kayıt da var, iki kez görünecek';

String _summary(ImportReport r) {
  if (r.added + r.updated + r.removed == 0) {
    return 'Portaldan eşitlendi, değişiklik yok.';
  }
  return 'Portaldan eşitlendi: ${r.added} yeni, ${r.updated} güncellenen, '
      '${r.removed} silinen kayıt.';
}

/// Portal e-posta ve şifresini sorar. Giriş olursa true.
Future<bool> showPortalSignIn(BuildContext context) async {
  final email = TextEditingController(text: await portal.signedInEmail());
  final password = TextEditingController();
  String? error;
  var busy = false;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) {
        Future<void> submit() async {
          setState(() => (busy, error) = (true, null));
          try {
            await portal.signIn(email.text, password.text);
            if (c.mounted) Navigator.pop(c, true);
          } on PortalError catch (e) {
            setState(() => (busy, error) = (false, e.message));
          }
        }

        return AlertDialog(
          title: const Text('Veli portalına giriş'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Portala hangi hesapla giriyorsan onunla gir. Şifre '
                'saklanmaz; oturum bu cihazın anahtar zincirinde durur.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'E-posta'),
              ),
              TextField(
                controller: password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: 'Şifre',
                  errorText: error,
                ),
                onSubmitted: (_) => busy ? null : submit(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: busy ? null : submit,
              child: const Text('Giriş yap'),
            ),
          ],
        );
      },
    ),
  );
  return ok == true;
}

/// Ayarlar'daki "Veli portalı" bölümü.
class PortalSection extends StatefulWidget {
  const PortalSection({super.key});

  @override
  State<PortalSection> createState() => _PortalSectionState();
}

class _PortalSectionState extends State<PortalSection> {
  String? _email;
  bool _onStart = false;
  DateTime? _last;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  Future<void> _load() async {
    final db = DbScope.of(context);
    final email = await portal.signedInEmail();
    final onStart = await db.portalSyncOnStart();
    final last = await db.portalLastSync();
    if (mounted) {
      setState(() {
        _email = email;
        _onStart = onStart;
        _last = last;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _last;
    return Column(
      children: [
        const ListTile(title: Text('Veli portalı'), dense: true),
        ListTile(
          leading: const Icon(Icons.sync),
          title: const Text('Portaldan eşitle'),
          subtitle: Text(
            _email == null
                ? 'Önce portal hesabınla giriş yap'
                : last == null
                ? '$_email · henüz eşitlenmedi'
                : '$_email · son eşitleme ${dayMonth.format(last)} '
                      '${hm.format(last)}',
          ),
          onTap: () async {
            await syncFromPortal(context);
            await _load();
          },
        ),
        if (_email != null) ...[
          SwitchListTile(
            title: const Text('Uygulama açılınca eşitle'),
            value: _onStart,
            onChanged: (v) async {
              setState(() => _onStart = v);
              await DbScope.of(context).setPortalSyncOnStart(v);
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Portal oturumunu kapat'),
            onTap: () async {
              await portal.signOut();
              await _load();
            },
          ),
        ],
      ],
    );
  }
}
