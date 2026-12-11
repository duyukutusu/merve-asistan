import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../assistant/api_key_store.dart';
import '../assistant/assistant.dart';
import '../assistant/claude_client.dart';
import '../data/database.dart';
import 'children_page.dart';
import 'common.dart';

/// Ana ekran: Merve konuşur ya da yazar, asistan değişiklikleri önerir,
/// Merve onaylar.
class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, this.clientFactory});

  /// Testlerde sahte Claude istemcisi vermek için.
  final ClaudeClient Function(String apiKey)? clientFactory;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _speech = SpeechToText();
  bool? _speechReady; // null: denenmedi
  bool _listening = false;
  bool _busy = false;
  String? _error;
  AssistantResult? _result;
  List<bool> _selected = [];

  @override
  void dispose() {
    _speech.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ ses

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    _speechReady ??= await _speech
        .initialize(
          onError: (e) => setState(() {
            _listening = false;
            if (e.permanent) _error = _speechErrorText(e.errorMsg);
          }),
          onStatus: (s) {
            if (s == SpeechToText.doneStatus ||
                s == SpeechToText.notListeningStatus) {
              if (mounted) setState(() => _listening = false);
            }
          },
        )
        .catchError((_) => false);
    if (_speechReady != true) {
      setState(
        () => _error = Platform.isWindows
            ? 'Mikrofon başlatılamadı. Metin kutusuna tıklayıp Win + H ile Windows diktesini kullanın.'
            : 'Mikrofon ya da konuşma tanıma izni verilmedi. Sistem Ayarları > Gizlilik bölümünden izin verin.',
      );
      return;
    }
    setState(() {
      _error = null;
      _listening = true;
    });
    final before = _text.text.trim();
    await _speech.listen(
      onResult: (r) => setState(() {
        _text.text = [
          before,
          r.recognizedWords,
        ].where((s) => s.isNotEmpty).join(' ');
        _text.selection = TextSelection.collapsed(offset: _text.text.length);
      }),
      listenOptions: SpeechListenOptions(
        localeId: 'tr_TR',
        listenMode: ListenMode.dictation,
        partialResults: true,
        // Ses kaydı cihazdan çıkmaz (Apple cihazlarında).
        onDevice: Platform.isIOS || Platform.isMacOS,
        pauseFor: const Duration(seconds: 4),
        listenFor: const Duration(minutes: 2),
      ),
    );
  }

  String _speechErrorText(String code) => switch (code) {
    'error_language_unavailable' || 'error_language_not_supported' => 'Bu cihazda Türkçe konuşma tanıma yüklü değil. Sistem Ayarları > Klavye > Dikte bölümünden Türkçe\'yi ekleyin.',
    'error_permission' => 'Mikrofon izni verilmedi.',
    _ => 'Ses anlaşılamadı ($code). Yeniden deneyin ya da yazın.',
  };

  // ------------------------------------------------------------- gönderme

  Future<void> _send() async {
    final command = _text.text.trim();
    if (command.isEmpty || _busy) return;
    if (_listening) await _speech.stop();
    final key = await ApiKeyStore.read();
    if (!mounted) return;
    if (key == null) {
      await showApiKeyDialog(context);
      return;
    }
    final db = DbScope.of(context);
    setState(() {
      _busy = true;
      _listening = false;
      _error = null;
      _result = null;
    });
    try {
      final client =
          widget.clientFactory?.call(key) ?? ClaudeClient(apiKey: key);
      final r = await Assistant(db, client).run(command);
      setState(() {
        _result = r;
        _selected = List.filled(r.changes.length, true);
      });
    } on AssistantException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Beklenmeyen hata: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final r = _result!;
    final chosen = [
      for (var i = 0; i < r.changes.length; i++)
        if (_selected[i]) r.changes[i],
    ];
    if (chosen.isEmpty) return;
    final db = DbScope.of(context);
    setState(() => _busy = true);
    try {
      final n = await applyChanges(db, chosen);
      if (!mounted) return;
      toast(context, '$n değişiklik uygulandı.');
      setState(() {
        _result = r.openChildIds.isEmpty
            ? null
            : AssistantResult(
                reply: r.reply,
                changes: const [],
                openChildIds: r.openChildIds,
              );
        _text.clear();
      });
    } catch (e) {
      setState(
        () => _error = 'Uygulanırken hata: $e. Uygulanmayanlar listede kaldı.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _discard() => setState(() {
    _result = null;
    _error = null;
  });

  // ------------------------------------------------------------------ ekran

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final micAvailable =
        Platform.isIOS || Platform.isMacOS || Platform.isWindows;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asistan'),
        actions: [
          IconButton(
            tooltip: 'API anahtarı',
            icon: const Icon(Icons.key),
            onPressed: () => showApiKeyDialog(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter, control: true):
                  _send,
              const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                  _send,
            },
            child: TextField(
              controller: _text,
              focusNode: _focus,
              autofocus: true,
              minLines: 3,
              maxLines: 8,
              enabled: !_busy,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: 'Ne yapalım?',
                hintText: 'Örn: Ali için 15 Aralık saat 12\'ye randevu oluştur. Aile 2500 lira nakit ödedi. Son durumunu göster.',
                helperText: Platform.isWindows
                    ? 'Konuşmak için mikrofona basın ya da metin kutusuna tıklayıp Win + H. Göndermek: Ctrl + Enter'
                    : 'Konuşmak için mikrofona basın. Göndermek: ${Platform.isMacOS ? '⌘' : 'Ctrl'} + Enter',
                helperMaxLines: 2,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (micAvailable)
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _toggleMic,
                  icon: Icon(_listening ? Icons.stop : Icons.mic),
                  label: Text(_listening ? 'Dinliyorum… durdur' : 'Konuş'),
                  style: _listening
                      ? FilledButton.styleFrom(
                          backgroundColor: cs.errorContainer,
                        )
                      : null,
                ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _busy ? null : _send,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: const Text('Gönder'),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_error!, semanticsLabel: 'Hata: $_error'),
              ),
            ),
          ],
          if (_result != null) ..._resultView(cs, _result!),
        ],
      ),
    );
  }

  List<Widget> _resultView(ColorScheme cs, AssistantResult r) {
    final db = DbScope.of(context);
    return [
      const SizedBox(height: 16),
      if (r.reply.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(r.reply),
          ),
        ),
      if (r.openChildIds.isNotEmpty)
        FutureBuilder<List<ChildrenData>>(
          future: db.select(db.children).get(),
          builder: (context, snap) => Wrap(
            spacing: 8,
            children: [
              for (final k in (snap.data ?? const <ChildrenData>[]).where(
                (k) => r.openChildIds.contains(k.id),
              ))
                ActionChip(
                  avatar: const Icon(Icons.child_care, size: 18),
                  label: Text('${k.fullName} kartını aç'),
                  onPressed: () => Navigator.push(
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
          ),
        ),
      if (r.changes.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          'Onayınızı bekleyen ${r.changes.length} değişiklik',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (var i = 0; i < r.changes.length; i++)
          CheckboxListTile(
            value: _selected[i],
            onChanged: _busy ? null : (v) => setState(() => _selected[i] = v!),
            title: Text(r.changes[i].description),
            subtitle: r.changes[i].warning == null
                ? null
                : Text(
                    'Dikkat: ${r.changes[i].warning}',
                    style: TextStyle(color: cs.error),
                  ),
            controlAffinity: ListTileControlAffinity.leading,
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.icon(
              onPressed: _busy || !_selected.contains(true) ? null : _approve,
              icon: const Icon(Icons.check),
              label: Text('Onayla (${_selected.where((s) => s).length})'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _busy ? null : _discard,
              child: const Text('Vazgeç'),
            ),
          ],
        ),
      ],
    ];
  }
}

/// API anahtarını girme penceresi. Anahtar güvenli depoya yazılır.
Future<void> showApiKeyDialog(BuildContext context) async {
  final current = await ApiKeyStore.read();
  if (!context.mounted) return;
  final ctrl = TextEditingController();
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Claude API anahtarı'),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'sk-ant-…',
            helperText: current == null
                ? 'console.anthropic.com > API Keys bölümünden alınır.'
                : 'Kayıtlı bir anahtar var. Değiştirmek için yenisini yapıştırın.',
            helperMaxLines: 2,
          ),
        ),
      ),
      actions: [
        if (current != null)
          TextButton(
            onPressed: () async {
              await ApiKeyStore.write('');
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Anahtarı sil'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () async {
            if (ctrl.text.trim().isEmpty) return;
            await ApiKeyStore.write(ctrl.text);
            if (c.mounted) Navigator.pop(c);
          },
          child: const Text('Kaydet'),
        ),
      ],
    ),
  );
}
