// drift sütun tanımlarında check() içinde kendi getter'ına başvurmak olağandır.
// ignore_for_file: recursive_getters

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'enums.dart';

part 'database.g.dart';

const _uuid = Uuid();

/// Çocuk ve ailesi. Veli portalındaki `children` tablosuyla aynı kodu (C-014)
/// kullanır; yapay zekâya yalnızca bu kod gider.
class Children extends Table {
  TextColumn get id => text().clientDefault(() => _uuid.v4())();
  TextColumn get code => text().unique()();
  TextColumn get fullName => text()();
  DateTimeColumn get birthDate => dateTime().nullable()();
  TextColumn get status =>
      textEnum<ChildStatus>().withDefault(Constant(ChildStatus.aday.name))();
  TextColumn get guardianName => text().withDefault(const Constant(''))();
  TextColumn get guardianPhone => text().withDefault(const Constant(''))();
  TextColumn get school => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt =>
      dateTime().clientDefault(() => DateTime.now())();

  @override
  Set<Column> get primaryKey => {id};
}

/// Takvimdeki randevu. Henüz kaydı açılmamış bir aile için `childId` boş
/// kalabilir, o zaman `title` görünür.
class Appointments extends Table {
  TextColumn get id => text().clientDefault(() => _uuid.v4())();
  TextColumn get childId => text().nullable().references(
    Children,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get kind => textEnum<AppointmentKind>()();
  DateTimeColumn get startsAt => dateTime()();
  IntColumn get durationMin => integer()
      .withDefault(const Constant(40))
      .check(durationMin.isBetweenValues(10, 240))();
  TextColumn get status => textEnum<AppointmentStatus>().withDefault(
    Constant(AppointmentStatus.planlandi.name),
  )();
  TextColumn get note => text().withDefault(const Constant(''))();

  /// Seans "yapıldı" veya "gelmedi" olunca, pakete dahil değilse yazılan ücret.
  /// Pakete dahilse boş kalır.
  IntColumn get fee => integer().nullable()();

  /// Bu randevu bir paketten mi düştü.
  TextColumn get packageId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Güncel fiyat listesi; yılbaşı zammı gibi değişiklikler buradan yapılır.
class Prices extends Table {
  TextColumn get kind => textEnum<PriceKind>()();
  IntColumn get amount => integer().check(amount.isBiggerOrEqualValue(0))();

  @override
  Set<Column> get primaryKey => {kind};
}

/// Ailenin aldığı paket. Satın alma anındaki fiyat ve seans sayısı saklanır,
/// sonradan zam yapılsa da eski paket değişmez. Süre sınırı yoktur.
class Packages extends Table {
  TextColumn get id => text().clientDefault(() => _uuid.v4())();
  TextColumn get childId =>
      text().references(Children, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => textEnum<PriceKind>()();
  IntColumn get price => integer()();
  IntColumn get sessionCount => integer()();
  BoolColumn get includesEvaluation =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get purchasedOn => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Alınan her ödeme: ne zaman, ne kadar, nasıl.
class Payments extends Table {
  TextColumn get id => text().clientDefault(() => _uuid.v4())();
  TextColumn get childId =>
      text().references(Children, #id, onDelete: KeyAction.cascade)();
  IntColumn get amount => integer().check(amount.isBiggerThanValue(0))();
  DateTimeColumn get paidOn => dateTime()();
  TextColumn get method => textEnum<PaymentMethod>()();
  TextColumn get timing => textEnum<PaymentTiming>()();
  TextColumn get receiptNo => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Basit anahtar-değer ayarları.
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Aile başına belge durumu. Satır yoksa belge "eksik" sayılır.
class ChildDocuments extends Table {
  TextColumn get childId =>
      text().references(Children, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => textEnum<DocumentKind>()();
  TextColumn get status => textEnum<DocumentStatus>()();
  DateTimeColumn get updatedAt =>
      dateTime().clientDefault(() => DateTime.now())();

  @override
  Set<Column> get primaryKey => {childId, kind};
}

/// Çocuğun sağlık bilgileri (özel nitelikli veri). Veli portalındaki
/// `child_health` ile aynı alanlar. Yapay zekâya hiçbir zaman gitmez.
class ChildHealth extends Table {
  TextColumn get childId =>
      text().references(Children, #id, onDelete: KeyAction.cascade)();
  TextColumn get medicalHistory => text().withDefault(const Constant(''))();
  TextColumn get allergies => text().withDefault(const Constant(''))();
  TextColumn get medications => text().withDefault(const Constant(''))();
  TextColumn get referringMd => text().withDefault(const Constant(''))();
  TextColumn get assessmentSummary => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {childId};
}

/// Veli portalından gelmiş kayıtlar. Eşitlemede portalda artık olmayan
/// kayıtları bulmak için tutulur; uygulamada açılan kayıtlar burada yoktur
/// ve eşitleme onlara dokunmaz.
class PortalRows extends Table {
  /// `children`, `appointments` ya da `payments`.
  TextColumn get kind => text()();
  TextColumn get id => text()();

  @override
  Set<Column> get primaryKey => {kind, id};
}

/// Veritabanının klasörü: buluta eşitlenebilen Belgeler yerine yalnızca bu
/// cihazda kalan uygulama klasörü (Windows: %LOCALAPPDATA%\merve_asistan,
/// Mac ve iPhone: Application Support).
Future<Directory> localDataDirectory() async {
  final dir = Platform.isWindows
      ? Directory(
          p.join(Platform.environment['LOCALAPPDATA']!, 'merve_asistan'),
        )
      : await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  // İlk sürümler Belgeler'e yazıyordu; oradaki dosya bir kez buraya taşınır.
  final old = (await getApplicationDocumentsDirectory()).path;
  if (!File(p.join(dir.path, 'merve_asistan.sqlite')).existsSync()) {
    for (final ext in ['', '-wal', '-shm']) {
      final f = File(p.join(old, 'merve_asistan.sqlite$ext'));
      if (f.existsSync()) {
        await f.rename(p.join(dir.path, 'merve_asistan.sqlite$ext'));
      }
    }
  }
  return dir;
}

/// Takvimde gösterilecek randevu + varsa çocuğun adı.
class AppointmentView {
  AppointmentView(this.appointment, this.child);
  final Appointment appointment;
  final ChildrenData? child;

  String get displayName =>
      child?.fullName ??
      (appointment.title.isEmpty ? 'İsimsiz' : appointment.title);

  DateTime get endsAt =>
      appointment.startsAt.add(Duration(minutes: appointment.durationMin));
}

/// Bir çocuğun belge kontrol listesi satırı.
class DocumentRow {
  DocumentRow(this.kind, this.status);
  final DocumentKind kind;
  final DocumentStatus status;

  bool get isMissing => kind.required && status != DocumentStatus.tamamlandi;
}

@DriftDatabase(
  tables: [
    Children,
    Appointments,
    ChildDocuments,
    ChildHealth,
    Prices,
    Packages,
    Payments,
    Settings,
    PortalRows,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'merve_asistan',
              native: const DriftNativeOptions(
                databaseDirectory: localDataDirectory,
              ),
            ),
      );

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      for (final k in PriceKind.values) {
        await into(prices)
            .insert(PricesCompanion.insert(kind: k, amount: k.defaultAmount));
      }
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(childHealth);
      if (from < 3) await m.createTable(portalRows);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // ---------------------------------------------------------------- Çocuklar

  Stream<List<ChildrenData>> watchChildren() => (select(
    children,
  )..orderBy([(c) => OrderingTerm.asc(c.fullName)])).watch();

  /// Sıradaki boş çocuk kodunu üretir: C-001, C-002, ...
  Future<String> nextChildCode() async {
    final codes = await (selectOnly(
      children,
    )..addColumns([children.code])).map((r) => r.read(children.code)!).get();
    var max = 0;
    for (final c in codes) {
      final n = int.tryParse(c.replaceFirst('C-', ''));
      if (n != null && n > max) max = n;
    }
    return 'C-${(max + 1).toString().padLeft(3, '0')}';
  }

  Future<String> addChild({
    required String fullName,
    DateTime? birthDate,
    ChildStatus status = ChildStatus.aday,
    String guardianName = '',
    String guardianPhone = '',
    String school = '',
  }) async {
    final code = await nextChildCode();
    final row = await into(children).insertReturning(
      ChildrenCompanion.insert(
        code: code,
        fullName: fullName.trim(),
        birthDate: Value(birthDate),
        status: Value(status),
        guardianName: Value(guardianName.trim()),
        guardianPhone: Value(guardianPhone.trim()),
        school: Value(school.trim()),
      ),
    );
    return row.id;
  }

  Future<void> updateChild(ChildrenData child) =>
      update(children).replace(child);

  Stream<ChildHealthData?> watchHealth(String childId) => (select(
    childHealth,
  )..where((h) => h.childId.equals(childId))).watchSingleOrNull();

  // --------------------------------------------------------------- Randevular

  Stream<List<AppointmentView>> watchAppointments(DateTime from, DateTime to) {
    final q =
        select(appointments).join([
            leftOuterJoin(
              children,
              children.id.equalsExp(appointments.childId),
            ),
          ])
          ..where(
            appointments.startsAt.isBiggerOrEqualValue(from) &
                appointments.startsAt.isSmallerThanValue(to),
          )
          ..orderBy([OrderingTerm.asc(appointments.startsAt)]);
    return q.watch().map(
      (rows) => rows
          .map(
            (r) => AppointmentView(
              r.readTable(appointments),
              r.readTableOrNull(children),
            ),
          )
          .toList(),
    );
  }

  Future<String> addAppointment({
    String? childId,
    String title = '',
    required AppointmentKind kind,
    required DateTime startsAt,
    int? durationMin,
    String note = '',
  }) async {
    final row = await into(appointments).insertReturning(
      AppointmentsCompanion.insert(
        childId: Value(childId),
        title: Value(title.trim()),
        kind: kind,
        startsAt: startsAt,
        durationMin: Value(durationMin ?? kind.defaultMinutes),
        note: Value(note),
      ),
    );
    return row.id;
  }

  Future<void> moveAppointment(String id, DateTime newStart) =>
      (update(appointments)..where((a) => a.id.equals(id))).write(
        AppointmentsCompanion(startsAt: Value(newStart)),
      );

  /// Durumu değiştirir ve ücreti yeniden hesaplar.
  ///
  /// * Yapıldı: paketten düşer; paket bitmişse güncel fiyat yazılır.
  /// * Gelmedi: [deductNoShowKey] ayarı açıksa yapıldı gibi işlenir,
  ///   kapalıysa (varsayılan) ücret yazılmaz.
  /// * Planlandı / iptal: ücret ve paket bağı kaldırılır.
  Future<void> setAppointmentStatus(String id, AppointmentStatus status) =>
      transaction(() async {
        final appt = await (select(
          appointments,
        )..where((a) => a.id.equals(id))).getSingle();
        // Önce bu randevunun kendi bağını çöz ki bakiye doğru hesaplansın.
        await (update(appointments)..where((a) => a.id.equals(id))).write(
          const AppointmentsCompanion(fee: Value(null), packageId: Value(null)),
        );

        var charge = status == AppointmentStatus.yapildi;
        if (status == AppointmentStatus.gelmedi) {
          charge = await deductNoShow();
        }
        String? packageId;
        int? fee;
        if (charge &&
            appt.childId != null &&
            appt.kind != AppointmentKind.gorusme) {
          packageId = await _packageWithRoom(appt.childId!, appt.kind);
          if (packageId == null) {
            fee = await priceOf(
              appt.kind == AppointmentKind.degerlendirme
                  ? PriceKind.onDegerlendirme
                  : PriceKind.tekSeans,
            );
          }
        }
        await (update(appointments)..where((a) => a.id.equals(id))).write(
          AppointmentsCompanion(
            status: Value(status),
            fee: Value(fee),
            packageId: Value(packageId),
          ),
        );
      });

  /// Çocuğun bu tür randevuyu karşılayabilecek, en eski, yeri olan paketi.
  Future<String?> _packageWithRoom(String childId, AppointmentKind kind) async {
    final pkgs =
        await (select(packages)
              ..where((p) => p.childId.equals(childId))
              ..orderBy([(p) => OrderingTerm.asc(p.purchasedOn)]))
            .get();
    for (final p in pkgs) {
      final used =
          await (select(appointments)..where(
                (a) => a.packageId.equals(p.id) & a.kind.equalsValue(kind),
              ))
              .get();
      final capacity = kind == AppointmentKind.degerlendirme
          ? (p.includesEvaluation ? 1 : 0)
          : p.sessionCount;
      if (used.length < capacity) return p.id;
    }
    return null;
  }

  Future<void> deleteAppointment(String id) =>
      (delete(appointments)..where((a) => a.id.equals(id))).go();

  /// [start]–[start + minutes] aralığıyla çakışan, iptal edilmemiş randevular.
  /// [ignoreId] taşınan randevunun kendisini hariç tutmak için.
  Future<List<AppointmentView>> overlapping(
    DateTime start,
    int minutes, {
    String? ignoreId,
  }) async {
    final end = start.add(Duration(minutes: minutes));
    final dayStart = DateTime(start.year, start.month, start.day);
    final rows = await watchAppointments(
      dayStart,
      dayStart.add(const Duration(days: 1)),
    ).first;
    return rows
        .where(
          (v) =>
              v.appointment.id != ignoreId &&
              v.appointment.status != AppointmentStatus.iptal &&
              v.appointment.startsAt.isBefore(end) &&
              v.endsAt.isAfter(start),
        )
        .toList();
  }

  // ----------------------------------------------------------------- Belgeler

  /// Tüm çocukların belge durumları: çocuk id → tür → durum.
  Stream<Map<String, Map<DocumentKind, DocumentStatus>>>
  watchDocumentStatuses() => select(childDocuments).watch().map((rows) {
    final out = <String, Map<DocumentKind, DocumentStatus>>{};
    for (final r in rows) {
      (out[r.childId] ??= {})[r.kind] = r.status;
    }
    return out;
  });

  Future<void> setDocumentStatus(
    String childId,
    DocumentKind kind,
    DocumentStatus status,
  ) => into(childDocuments).insertOnConflictUpdate(
    ChildDocumentsCompanion.insert(
      childId: childId,
      kind: kind,
      status: status,
      updatedAt: Value(DateTime.now()),
    ),
  );
}

extension Finance on AppDatabase {
  static const deductNoShowKey = 'deduct_no_show';

  Future<bool> deductNoShow() async {
    final row = await (select(
      settings,
    )..where((s) => s.key.equals(deductNoShowKey))).getSingleOrNull();
    return row?.value == 'true';
  }

  Future<void> setDeductNoShow(bool on) => into(settings)
      .insertOnConflictUpdate(
        SettingsCompanion.insert(key: deductNoShowKey, value: '$on'),
      );

  Stream<Map<PriceKind, int>> watchPrices() =>
      select(prices)
          .watch()
          .map((rows) => {for (final r in rows) r.kind: r.amount});

  Future<int> priceOf(PriceKind kind) async =>
      (await (select(
        prices,
      )..where((p) => p.kind.equalsValue(kind))).getSingleOrNull())?.amount ??
      kind.defaultAmount;

  Future<void> setPrice(PriceKind kind, int amount) => into(
    prices,
  ).insertOnConflictUpdate(PricesCompanion.insert(kind: kind, amount: amount));

  /// Güncel fiyattan paket satar. Tek seans paket değildir; onun ücreti
  /// seans yapıldığında yazılır.
  Future<String> sellPackage(
    String childId,
    PriceKind kind, {
    DateTime? on,
    int? price,
  }) async {
    assert(kind != PriceKind.tekSeans && kind != PriceKind.onDegerlendirme);
    final row = await into(packages).insertReturning(
      PackagesCompanion.insert(
        childId: childId,
        kind: kind,
        price: price ?? await priceOf(kind),
        sessionCount: kind.sessionCount,
        includesEvaluation: Value(kind.includesEvaluation),
        purchasedOn: on ?? DateTime.now(),
      ),
    );
    return row.id;
  }

  Future<void> addPayment({
    required String childId,
    required int amount,
    required PaymentMethod method,
    required PaymentTiming timing,
    DateTime? paidOn,
    String note = '',
  }) => into(payments).insert(
    PaymentsCompanion.insert(
      childId: childId,
      amount: amount,
      paidOn: paidOn ?? DateTime.now(),
      method: method,
      timing: timing,
      note: Value(note),
    ),
  );

  Stream<List<Payment>> watchPayments(String childId) =>
      (select(payments)
            ..where((p) => p.childId.equals(childId))
            ..orderBy([(p) => OrderingTerm.desc(p.paidOn)]))
          .watch();

  Stream<List<Package>> watchPackages(String childId) =>
      (select(packages)
            ..where((p) => p.childId.equals(childId))
            ..orderBy([(p) => OrderingTerm.desc(p.purchasedOn)]))
          .watch();

  /// Bir çocuğun hesap özeti.
  Future<Account> account(String childId) async {
    final pkgs = await (select(
      packages,
    )..where((p) => p.childId.equals(childId))).get();
    final appts = await (select(
      appointments,
    )..where((a) => a.childId.equals(childId))).get();
    final pays = await (select(
      payments,
    )..where((p) => p.childId.equals(childId))).get();
    final charged =
        pkgs.fold<int>(0, (s, p) => s + p.price) +
        appts.fold<int>(0, (s, a) => s + (a.fee ?? 0));
    final paid = pays.fold<int>(0, (s, p) => s + p.amount);
    final capacity = pkgs.fold<int>(0, (s, p) => s + p.sessionCount);
    final used = appts
        .where((a) => a.packageId != null && a.kind == AppointmentKind.seans)
        .length;
    return Account(charged: charged, paid: paid, sessionsLeft: capacity - used);
  }

  /// Bakiye değişince yeniden hesaplanan, borcu olan ailelerin listesi için.
  Stream<Map<String, Account>> watchAccounts() {
    final trigger = customSelect(
      'SELECT 1',
      readsFrom: {packages, appointments, payments, children},
    ).watch();
    return trigger.asyncMap((_) async {
      final kids = await select(children).get();
      return {for (final c in kids) c.id: await account(c.id)};
    });
  }
}

class Account {
  Account({
    required this.charged,
    required this.paid,
    required this.sessionsLeft,
  });

  /// Paketler + paket dışı seans ücretleri.
  final int charged;
  final int paid;

  /// Paketlerde kalan seans.
  final int sessionsLeft;

  /// Pozitifse aile borçlu, negatifse fazla ödemiş.
  int get balance => charged - paid;
}

/// Bir çocuğun tüm belge satırları; kaydı olmayan belge "eksik"tir.
List<DocumentRow> documentRowsFor(
  Map<DocumentKind, DocumentStatus>? statuses,
) => DocumentKind.values
    .map((k) => DocumentRow(k, statuses?[k] ?? DocumentStatus.eksik))
    .toList();
