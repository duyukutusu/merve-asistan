import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:merve_asistan/data/database.dart';
import 'package:merve_asistan/data/enums.dart';
import 'package:merve_asistan/data/portal_client.dart';
import 'package:merve_asistan/data/portal_import.dart';

/// Uydurma portal verisi (portal_import_test ile aynı dosya), her çağrıda
/// değiştirilebilir yeni bir kopya.
Json fixture() {
  final csv = File('test/fixtures/portal_export.csv').readAsStringSync();
  return jsonDecode(
    csv
        .substring(csv.indexOf('\n') + 1)
        .trim()
        .replaceFirst(RegExp(r'^"'), '')
        .replaceFirst(RegExp(r'"$'), '')
        .replaceAll('""', '"'),
  ) as Json;
}

const kid1 = '11111111-0000-0000-0000-000000000001';
const kid2 = '11111111-0000-0000-0000-000000000002';
const kid3 = '11111111-0000-0000-0000-000000000003';
const s1 = '22222222-0000-0000-0000-000000000001';
const s4 = '22222222-0000-0000-0000-000000000004';
const s5 = '22222222-0000-0000-0000-000000000005';
const p1 = '33333333-0000-0000-0000-000000000001';
const p2 = '33333333-0000-0000-0000-000000000002';

List<Json> rows(Json d, String k) => (d[k] as List).cast<Json>();
Json byId(Json d, String k, String id) =>
    rows(d, k).firstWhere((r) => (r['id'] ?? r['child_id']) == id);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<ImportReport> sync(Json d) =>
      db.importPortal(PortalExport.fromJson(d), apply: true, mirror: true);

  group('eşitleme', () {
    test('ilk eşitleme dosyadan içe aktarmayla aynı', () async {
      final r = await sync(fixture());
      expect(r.applied, isTrue);
      expect(r.problems, isEmpty);
      expect(r.childrenAdded, 3);
      expect(r.appointmentsAdded, 5);
      expect(r.paymentsAdded, 2);
      expect((await db.account(kid1)).balance, 500);

      final again = await sync(fixture());
      expect(again.added + again.updated + again.removed, 0);
      expect(again.warnings, isEmpty);
    });

    test('portaldaki değişiklik uygulamaya gelir', () async {
      await sync(fixture());
      final d = fixture();
      byId(d, 'children', kid1)['last_name'] = 'Bir-Yeni';
      byId(d, 'children', kid2)['status'] = 'active';
      byId(d, 'sessions', s4)['status'] = 'attended';
      byId(d, 'sessions', s4)['scheduled_at'] = '2026-12-16T08:00:00+00:00';
      byId(d, 'payments', p1)['amount'] = 2500.0;
      byId(d, 'payments', p1)['method'] = 'nakit';
      byId(d, 'child_health', kid1)['allergies'] = 'Fıstık';
      byId(d, 'balances', kid1)['total_fee'] = 5000.0;
      byId(d, 'balances', kid1)['total_paid'] = 2500.0;

      final r = await sync(d);
      expect(r.problems, isEmpty);
      expect(r.warnings, isEmpty);
      expect(r.childrenUpdated, 2);
      expect(r.appointmentsUpdated, 1);
      expect(r.paymentsUpdated, 1);
      expect(r.healthUpdated, 1);
      expect(r.added + r.removed, 0);

      final k1 = await (db.select(
        db.children,
      )..where((c) => c.id.equals(kid1))).getSingle();
      expect(k1.fullName, 'Çocuk Bir-Yeni');
      expect(k1.code, 'C-002'); // kod değişmez
      final a = await (db.select(
        db.appointments,
      )..where((x) => x.id.equals(s4))).getSingle();
      expect(a.status, AppointmentStatus.yapildi);
      expect(a.fee, 2500);
      expect(a.startsAt.toUtc(), DateTime.utc(2026, 12, 16, 8));
      expect((await db.watchHealth(kid1).first)!.allergies, 'Fıstık');
      expect((await db.account(kid1)).balance, 2500);
    });

    test('portalda silinen kayıt uygulamadan da silinir, '
        'uygulamada açılan kayda dokunulmaz', () async {
      await sync(fixture());
      final mine = await db.addChild(fullName: 'Elle Girilen');
      await db.addPayment(
        childId: kid1,
        amount: 100,
        method: PaymentMethod.nakit,
        timing: PaymentTiming.seansta,
      );
      final d = fixture();
      rows(d, 'sessions').removeWhere((s) => s['id'] == s5);
      rows(d, 'payments').removeWhere((p) => p['id'] == p2);
      rows(d, 'children').removeWhere((c) => c['id'] == kid2);
      rows(d, 'balances').firstWhere((b) => b['child_id'] == kid3)
        ..['total_fee'] = 0.0
        ..['total_paid'] = 0.0;

      final r = await sync(d);
      expect(r.problems, isEmpty);
      expect(r.removed, 3);
      final kids = {for (final c in await db.select(db.children).get()) c.id};
      expect(kids, containsAll([kid1, kid3, mine]));
      expect(kids, isNot(contains(kid2)));
      expect(
        (await db.select(db.appointments).get()).map((a) => a.id),
        isNot(contains(s5)),
      );
      // Elle girilen 100 ₺ kalır; bakiye farkı yalnızca uyarıdır.
      expect((await db.account(kid1)).balance, 400);
      expect(r.warnings.single, contains('Çocuk Bir'));
    });

    test(
      'Merve\'nin nota eklediği satır kalır, portal satırı yenilenir',
      () async {
        await sync(fixture());
        final k = await (db.select(
          db.children,
        )..where((c) => c.id.equals(kid1))).getSingle();
        await db.updateChild(k.copyWith(notes: '${k.notes}\nOkulu değişecek'));
        final d = fixture();
        byId(d, 'children', kid1)['diagnosis_tags'] = ['otizm'];
        await sync(d);
        final now = await (db.select(
          db.children,
        )..where((c) => c.id.equals(kid1))).getSingle();
        expect(now.notes, contains('Okulu değişecek'));
        expect(now.notes, contains('tanı etiketleri: otizm;'));
        expect(now.notes, isNot(contains('duyusal')));
      },
    );

    test('paketten düşülen seansın ücreti korunur', () async {
      await sync(fixture());
      await (db.update(db.appointments)..where((a) => a.id.equals(s1))).write(
        const AppointmentsCompanion(packageId: Value('pkg'), fee: Value(null)),
      );
      final r = await sync(fixture());
      expect(r.appointmentsUpdated, 0);
    });

    test('portaldan hiç çocuk gelmezse hiçbir şey silinmez', () async {
      await sync(fixture());
      final d = fixture();
      for (final k in ['children', 'sessions', 'payments', 'balances']) {
        rows(d, k).clear();
      }
      final r = await sync(d);
      expect(r.applied, isFalse);
      expect(r.problems, hasLength(1));
      expect(await db.select(db.children).get(), hasLength(3));
    });

    test('dosyadan içe aktarılanlar sonraki eşitlemede tanınır', () async {
      await db.importPortal(PortalExport.fromJson(fixture()), apply: true);
      final d = fixture();
      rows(d, 'payments').removeWhere((p) => p['id'] == p2);
      rows(
        d,
        'balances',
      ).firstWhere((b) => b['child_id'] == kid3)['total_paid'] = 0.0;
      final r = await sync(d);
      expect(r.removed, 1);
      expect(r.childrenAdded, 0);
    });
  });

  test('sürüm 2 veritabanına portal tablosu eklenir', () async {
    final dir = await Directory.systemTemp.createTemp('merve');
    final file = File('${dir.path}/db.sqlite');
    var v = AppDatabase(NativeDatabase(file));
    await v.customStatement('DROP TABLE portal_rows');
    await v.customStatement('PRAGMA user_version = 2');
    await v.close();

    v = AppDatabase(NativeDatabase(file));
    final r = await v.importPortal(
      PortalExport.fromJson(fixture()),
      apply: true,
      mirror: true,
    );
    expect(r.applied, isTrue);
    expect(await v.select(v.portalRows).get(), hasLength(10));
    await v.close();
    await dir.delete(recursive: true);
  });

  group('portal istemcisi', () {
    late _MemoryStore store;
    late List<http.Request> requests;
    var role = 'owner';

    setUp(() {
      store = _MemoryStore();
      requests = [];
      role = 'owner';
    });

    PortalClient client() => PortalClient(
      store: store,
      client: MockClient((req) async {
        requests.add(req);
        final path = req.url.path;
        if (path == '/auth/v1/token') {
          final body = jsonDecode(req.body) as Json;
          final ok =
              body['password'] == 'dogru' || body['refresh_token'] == 'r1';
          return ok
              ? http.Response(
                  jsonEncode({
                    'access_token': 'a',
                    'refresh_token': 'r1',
                    'user': {'id': 'u1'},
                  }),
                  200,
                )
              : http.Response('{"error":"invalid_grant"}', 400);
        }
        expect(req.method, 'GET'); // portala asla yazılmaz
        expect(req.headers['Authorization'], 'Bearer a');
        final d = fixture();
        final table = path.split('/').last;
        final List<Json> out = switch (table) {
          'profiles' => [
            {'role': role},
          ],
          'guardians' => [
            for (final g in rows(d, 'guardians'))
              {
                'child_id': g['child_id'],
                'relation': g['relation'],
                'profiles': {'full_name': g['full_name'], 'phone': g['phone']},
              },
          ],
          'sessions' => [
            for (final s in rows(d, 'sessions'))
              {
                for (final e in s.entries)
                  if (e.key != 'private_note') e.key: e.value,
                'session_private_notes': s['private_note'] == null
                    ? null
                    : {'note': s['private_note']},
              },
          ],
          'child_balances' => rows(d, 'balances'),
          _ => rows(d, table),
        };
        return http.Response.bytes(utf8.encode(jsonEncode(out)), 200);
      }),
    );

    test('giriş, indirme ve eşitleme', () async {
      final c = client();
      expect(await c.signedInEmail(), isNull);
      await expectLater(
        c.signIn('merve@ornek.com', 'yanlis'),
        throwsA(isA<PortalError>()),
      );
      await c.signIn('merve@ornek.com', 'dogru');
      expect(await c.signedInEmail(), 'merve@ornek.com');
      expect(store.values.values, isNot(contains('dogru'))); // şifre yok

      final e = await c.download();
      final r = await db.importPortal(e, apply: true, mirror: true);
      expect(r.problems, isEmpty);
      expect(r.childrenAdded, 3);
      final k1 = await (db.select(
        db.children,
      )..where((x) => x.id.equals(kid1))).getSingle();
      expect(k1.guardianName, 'Anne Bir / Baba Bir');
      final a = await (db.select(
        db.appointments,
      )..where((x) => x.id.equals(s1))).getSingle();
      expect(a.note, contains('Özel not: Uydurma özel not'));
    });

    test('veli hesabıyla girilemez', () async {
      role = 'parent';
      await expectLater(
        client().signIn('veli@ornek.com', 'dogru'),
        throwsA(isA<PortalError>()),
      );
      expect(await client().signedInEmail(), isNull);
    });

    test('süresi dolan oturum kapanır', () async {
      store.values['portal_refresh_token'] = 'eski';
      store.values['portal_email'] = 'merve@ornek.com';
      await expectLater(client().download(), throwsA(isA<PortalError>()));
      expect(await client().signedInEmail(), isNull);
    });
  });
}

class _MemoryStore implements PortalSessionStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}
