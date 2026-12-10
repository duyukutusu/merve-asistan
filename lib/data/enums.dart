/// Uygulamadaki sabit seçenekler. Veritabanında `name` değeri saklanır,
/// bu yüzden mevcut bir değerin adını değiştirmek göç (migration) ister.
library;

enum ChildStatus {
  aday('Aday'),
  aktif('Aktif'),
  araVerdi('Ara verdi'),
  tamamladi('Tamamladı');

  const ChildStatus(this.label);
  final String label;
}

enum AppointmentKind {
  degerlendirme('Değerlendirme', 60),
  seans('Seans', 40),
  gorusme('Aile görüşmesi', 30);

  const AppointmentKind(this.label, this.defaultMinutes);
  final String label;
  final int defaultMinutes;
}

enum AppointmentStatus {
  planlandi('Planlandı'),
  yapildi('Yapıldı'),
  gelmedi('Gelmedi'),
  iptal('İptal');

  const AppointmentStatus(this.label);
  final String label;
}

/// Her aileden toplanan belgeler. Sıra, kontrol listesinde görünen sıradır.
enum DocumentKind {
  aydinlatmaMetni('KVKK aydınlatma metni', required: true),
  acikRizaSaglik('Sağlık verisi açık rızası', required: true),
  acikRizaYurtdisi('Yurt dışı aktarım açık rızası', required: true),
  tedaviOnam('Bilgilendirme ve onam', required: true),
  hizmetSozlesmesi('Hizmet sözleşmesi', required: true),
  ogretmenPaylasimRizasi('Öğretmenle bilgi paylaşımı rızası', required: false),
  gorselRiza('Fotoğraf/video rızası', required: false),
  duyusalOlcek('Duyusal ölçek formu (SPM-P)', required: true);

  const DocumentKind(this.label, {required this.required});
  final String label;

  /// Zorunlu belgeler eksikse çocuk kontrol listesinde kırmızı görünür.
  final bool required;
}

enum DocumentStatus {
  eksik('Eksik'),
  gonderildi('Gönderildi'),
  tamamlandi('Tamamlandı'),
  geriCekildi('Geri çekildi');

  const DocumentStatus(this.label);
  final String label;
}

/// Fiyat listesindeki kalemler. Tutarlar ayarlardan değiştirilebilir.
enum PriceKind {
  onDegerlendirme('Ön değerlendirme ve danışmanlık', 4000, 0, true),
  tekSeans('Tek seans', 3000, 1, false),
  baslangicPaketi('Başlangıç paketi (danışmanlık + 3 seans)', 10000, 3, true),
  onluProgram('10 seanslık program', 25000, 10, false);

  const PriceKind(
    this.label,
    this.defaultAmount,
    this.sessionCount,
    this.includesEvaluation,
  );
  final String label;

  /// Kuruşsuz TL.
  final int defaultAmount;

  /// Pakete dahil seans sayısı (değerlendirme hariç).
  final int sessionCount;

  /// Pakete ön değerlendirme/danışmanlık dahil mi.
  final bool includesEvaluation;
}

enum PaymentMethod {
  nakit('Nakit'),
  iban('IBAN / havale'),
  kart('Kart');

  const PaymentMethod(this.label);
  final String label;
}

enum PaymentTiming {
  seansta('Seansta'),
  haftalik('Haftalık'),
  pesin('Paket peşin');

  const PaymentTiming(this.label);
  final String label;
}
