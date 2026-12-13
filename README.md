# Merve Asistan

Ergoterapist Merve Seçildi Sönmez'in günlük işlerini (takvim, aile belgeleri,
paket ve ödeme takibi; ileride ev ödevi programı ve asistan) yöneten yerel
uygulama. Flutter ile yazılır; macOS ve iOS.

Veriler cihazda SQLite'ta durur (drift). Sunucu yoktur. Dosya, buluta
eşitlenmeyen uygulama klasöründedir (Belgeler değil; iCloud'a gitmez).

## Çalıştırma (Mac)

```bash
flutter pub get
flutter run -d macos          # Mac uygulaması
flutter run -d <iphone-id>    # iPhone (Xcode + Apple Geliştirici hesabı gerekir)
```

## Geliştirme

```bash
dart run build_runner build   # lib/data/database.dart değişince
flutter analyze
flutter test
```

## Ekranlar

Uygulama Takvim ile açılır. Mac'te solda yan menü, iPhone'da altta menü var.
Yazı tipi Plus Jakarta Sans, renkler Duyu Kutusu fiyat listesindeki yosun
yeşili ve bal sarısıdır (`lib/ui/theme.dart`).

- **Takvim:** haftalık ve aylık görünüm. Boş saate dokun = hızlı randevu,
  randevuya basılı tut ve sürükle = taşı, dokun = durum (yapıldı / gelmedi / iptal).
  Çakışmada uyarır. Bugün sütunu yeşil, şu anki saat sarı çizgiyle görünür.
  Yazdır düğmesi haftayı A4'e basar.
- **Çocuklar:** liste, arama, çocuk kartı (bakiye, belgeler, paketler, ödemeler).
- **Belgeler:** tüm ailelerin eksik belgeleri.
- **Ödemeler:** bekleyen alacak ve borçlu aileler, en yüksek borç üstte.
- **Ayarlar:** fiyat listesi (zam yalnızca yeni paketleri etkiler), gelinmeyen
  seansın paketten düşüp düşmeyeceği (varsayılan: düşmez), veli portalı.

## Asistan (sesli komut, şimdilik kapalı)

API bütçesi olmadığı için Asistan menüde yok; kodu duruyor
(`lib/assistant/`, `lib/ui/assistant_page.dart`). Geri açmak için
`lib/ui/app.dart` içindeki `_dests` listesine `AssistantPage` eklenir.

Merve konuşur ya da yazar, **Gönder**'e basar (⌘ + Enter). Claude
(`claude-opus-5-5`) komutu araç çağrılarına böler; çocuklar adıyla anılır.
Yazma araçları yalnızca öneri üretir, öneriler onay listesinde görünür,
Merve **Onayla** deyince uygulanır. API anahtarı Asistan ekranının sağ
üstündeki anahtar düğmesinden girilir (işletim sisteminin güvenli deposunda
saklanır). Geliştirmede `ANTHROPIC_API_KEY` ortam değişkeni de okunur.

## Ücret kuralları

- Paketler seans bazlıdır, süre sınırı yoktur. Satış anındaki fiyat saklanır.
- Seans "yapıldı" olunca çocuğun en eski, yeri olan paketinden düşer; paket
  yoksa güncel tek seans fiyatı yazılır. Değerlendirme, başlangıç paketine dahildir.
- Bakiye = paketler + paket dışı ücretler − ödemeler.

## Portaldan eşitleme

Ana kayıt veli portalıdır (Supabase); uygulamanın yerel veritabanı onun
kopyasıdır. Değişiklikler portala yazılır, uygulama portaldan indirir.

1. Ayarlar → **Portaldan eşitle** → Merve'nin portal e-posta ve şifresi.
   Şifre saklanmaz; oturum anahtar zincirinde durur. Yalnızca klinik hesabı
   (`owner`) kabul edilir, veli hesabıyla girilemez.
2. Sonra yan menünün altındaki **Portaldan eşitle** düğmesi ya da aynı satır tek tıkla eşitler.
   **Uygulama açılınca eşitle** açılırsa her açılışta sessizce eşitler.

Portaldan gelen çocuk, seans, ödeme ve sağlık kayıtları portaldakiyle aynı
yapılır, portalda silinenler uygulamadan da silinir. Uygulamada açılan
kayıtlara ve portalda olmayan alanlara (okul, paket, belge,
makbuz no, notun "Portaldan:" dışındaki satırları) dokunulmaz. Portaldan
gelmiş bir kaydı uygulamada değiştirmek bir sonraki eşitlemede geri alınır.
Portala hiçbir şey yazılmaz; istekler yalnızca okuma (`select`) yapar.
