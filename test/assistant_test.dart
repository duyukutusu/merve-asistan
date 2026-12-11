import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:merve_asistan/assistant/assistant.dart';
import 'package:merve_asistan/assistant/claude_client.dart';
import 'package:merve_asistan/assistant/pseudonymizer.dart';
import 'package:merve_asistan/data/database.dart';
import 'package:merve_asistan/data/enums.dart';

/// Claude'un yerine geçen sahte sunucu: sıradaki yanıtı döner ve giden
/// istekleri saklar.
class FakeClaude {
  FakeClaude(this.replies);
  final List<Map<String, dynamic>> replies;
  final requests = <Map<String, dynamic>>[];

  ClaudeClient client() => ClaudeClient(
    apiKey: 'test',
    httpClient: MockClient((req) async {
      requests.add(jsonDecode(req.body) as Map<String, dynamic>);
      return http.Response.bytes(
        utf8.encode(jsonEncode(replies[requests.length - 1])),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
}

Map<String, dynamic> toolUse(
  List<(String, Map<String, dynamic>)> calls, {
  String text = '',
}) => {
  'stop_reason': 'tool_use',
  'content': [
    if (text.isNotEmpty) {'type': 'text', 'text': text},
    for (var i = 0; i < calls.length; i++)
      {
        'type': 'tool_use',
        'id': 'tu_$i',
        'name': calls[i].$1,
        'input': calls[i].$2,
      },
  ],
};

Map<String, dynamic> done(String text) => {
  'stop_reason': 'end_turn',
  'content': [
    {'type': 'text', 'text': text},
  ],
};

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() => initializeDateFormatting('tr_TR'));

  group('Pseudonymizer', () {
    final ps = Pseudonymizer([
      ChildAlias(id: '1', code: 'C-001', fullName: 'Deneme Ali'),
      ChildAlias(id: '2', code: 'C-002', fullName: 'Deneme Ayşe'),
    ]);

    test('kayıtlı adı ve ekli halini koda çevirir, ortak soyadı eşlemez', () {
      expect(
        ps.hide("Ali'nin randevusunu perşembeye al"),
        "C-001'nin randevusunu perşembeye al",
      );
      expect(ps.hide('Deneme Ayşe gelmedi'), 'C-002 gelmedi');
      expect(ps.hide('ayşe ödedi'), 'C-002 ödedi');
    });

    test('kayıtsız büyük harfli adı gizler, sıradan kelimelere dokunmaz', () {
      final out = ps.hide(
        'Zeynep diye yeni çocuk var. Aile 2500 lira nakit ödedi.',
      );
      expect(out, 'KISI-1 diye yeni çocuk var. Aile 2500 lira nakit ödedi.');
      expect(ps.placeholderName('KISI-1'), 'Zeynep');
      expect(
        ps.reveal('KISI-1 ve C-001 için öneri hazır'),
        'Zeynep ve Deneme Ali için öneri hazır',
      );
    });
  });

  group('Assistant', () {
    late AppDatabase db;
    late String ali;
    final now = DateTime(2026, 12, 11, 16, 0);

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      ali = await db.addChild(
        fullName: 'Deneme Ali',
        status: ChildStatus.aktif,
      );
      await db.addChild(fullName: 'Deneme Ayşe', status: ChildStatus.aktif);
    });
    tearDown(() => db.close());

    test(
      'örnek komut: randevu + ödeme + özet; isimler Claude\'a gitmez',
      () async {
        final fake = FakeClaude([
          toolUse([
            (
              'create_appointment',
              {'child': 'C-001', 'kind': 'seans', 'start': '2026-12-15T12:00'},
            ),
            (
              'record_payment',
              {'child': 'C-001', 'amount': 2500, 'method': 'nakit'},
            ),
            ('child_summary', {'child': 'C-001'}),
            ('open_child', {'child': 'C-001'}),
          ]),
          done('C-001 için randevu ve ödeme onayınızda. Bakiyesi 0 TL.'),
        ]);
        final r = await Assistant(db, fake.client(), now: () => now).run(
          "Ali için 15 Aralık saat 12'ye randevu oluştur. Aile 2500 lira nakit ödedi. Son raporunu bana göster.",
        );

        final sent = jsonEncode([for (final r in fake.requests) r['messages']]);
        expect(sent, isNot(contains('Ali')));
        expect(sent, isNot(contains('Deneme')));
        expect(sent, contains('C-001'));

        expect(r.reply, contains('Deneme Ali'));
        expect(r.changes.map((c) => c.description), [
          'Randevu: Deneme Ali, 15 Aralık Salı 12:00, Seans (40 dk)',
          'Ödeme: Deneme Ali, 2.500 ₺, Nakit, Seansta, 11 Aralık Cuma',
        ]);
        expect(r.openChildIds, [ali]);

        // Onaydan önce hiçbir şey değişmedi.
        expect(await db.select(db.appointments).get(), isEmpty);
        await applyChanges(db, r.changes);
        final appts = await db.select(db.appointments).get();
        expect(appts.single.startsAt, DateTime(2026, 12, 15, 12));
        expect((await db.account(ali)).paid, 2500);
      },
    );

    test('yeni çocuk: KISI kodu cihazda gerçek ada çözülür', () async {
      final fake = FakeClaude([
        toolUse([
          ('create_child', {'name': 'KISI-1', 'status': 'aday'}),
          (
            'create_appointment',
            {
              'child': 'KISI-1',
              'kind': 'degerlendirme',
              'start': '2026-12-14T10:00',
            },
          ),
        ]),
        done('KISI-1 için kayıt ve değerlendirme randevusu hazır.'),
      ]);
      final r = await Assistant(db, fake.client(), now: () => now).run(
        'Zeynep diye yeni bir aile aradı, pazartesi 10\'a değerlendirme koy',
      );
      expect(jsonEncode(fake.requests), isNot(contains('Zeynep')));
      expect(r.reply, contains('Zeynep'));
      await applyChanges(db, r.changes);
      final z = (await db.select(db.children).get()).firstWhere(
        (k) => k.fullName == 'Zeynep',
      );
      final a = (await db.select(db.appointments).get()).single;
      expect(a.childId, z.id);
      expect(a.durationMin, 60);
    });

    test(
      'randevu taşıma: önce liste, sonra kodla taşı; çakışma uyarısı',
      () async {
        await db.addAppointment(
          childId: ali,
          kind: AppointmentKind.seans,
          startsAt: DateTime(2026, 12, 17, 10),
        );
        final ayse = (await db.select(db.children).get())
            .firstWhere((k) => k.fullName == 'Deneme Ayşe')
            .id;
        await db.addAppointment(
          childId: ayse,
          kind: AppointmentKind.seans,
          startsAt: DateTime(2026, 12, 18, 10),
        );
        final fake = FakeClaude([
          toolUse([
            (
              'list_appointments',
              {'from': '2026-12-14', 'to': '2026-12-20', 'child': 'C-001'},
            ),
          ]),
          toolUse([
            (
              'move_appointment',
              {'appointment': 'R1', 'start': '2026-12-18T10:00'},
            ),
          ]),
          done('Taşıma onayınızda.'),
        ]);
        final r = await Assistant(
          db,
          fake.client(),
          now: () => now,
        ).run("Ali'yi cumaya al");
        final listResult =
            (fake.requests[1]['messages'] as List).last['content'][0]['content']
                as String;
        expect(listResult, contains('"kod":"R1"'));
        expect(listResult, isNot(contains('Ali')));
        expect(r.changes.single.warning, contains('Deneme Ayşe'));
        await applyChanges(db, r.changes);
        final moved = (await db.select(db.appointments).get())
            .where((a) => a.childId == ali)
            .single;
        expect(moved.startsAt, DateTime(2026, 12, 18, 10));
      },
    );

    test(
      'hatalı araç girdisi Claude\'a hata olarak döner, değişiklik eklenmez',
      () async {
        final fake = FakeClaude([
          toolUse([
            (
              'record_payment',
              {'child': 'C-009', 'amount': 100, 'method': 'nakit'},
            ),
          ]),
          done('C-009 bulunamadı.'),
        ]);
        final r = await Assistant(
          db,
          fake.client(),
          now: () => now,
        ).run('test');
        final result =
            (fake.requests[1]['messages'] as List).last['content'][0];
        expect(result['is_error'], true);
        expect(r.changes, isEmpty);
      },
    );

    test('API hatası anlaşılır mesaja çevrilir', () async {
      final client = ClaudeClient(
        apiKey: 'x',
        httpClient: MockClient(
          (_) async => http.Response('{"error":{"message":"bad key"}}', 401),
        ),
      );
      expect(
        () => Assistant(db, client).run('test'),
        throwsA(
          isA<AssistantException>().having(
            (e) => e.message,
            'message',
            contains('API anahtarı'),
          ),
        ),
      );
    });
  });
}
