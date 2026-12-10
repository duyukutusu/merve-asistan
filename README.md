# Merve Asistan

Ergoterapist Merve Seçildi Sönmez'in günlük işlerini (takvim, aile belgeleri,
paket ve ödeme takibi; ileride ev ödevi programı ve asistan) yöneten yerel
uygulama. Flutter ile yazılır; önce macOS ve iOS, ileride Android, Windows ve web.

Veriler cihazda SQLite'ta durur (drift). Sunucu yoktur.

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

## Ekranlar (1. aşama)

- **Takvim:** haftalık ve aylık görünüm. Boş saate dokun = hızlı randevu,
  randevuya basılı tut ve sürükle = taşı, dokun = durum (yapıldı / gelmedi / iptal).
  Çakışmada uyarır.
- **Çocuklar:** liste, arama, çocuk kartı (belgeler, paketler, ödemeler, bakiye).
- **Belgeler:** tüm ailelerin eksik belgeleri.
- **Ödemeler:** borçlu aileler, en yüksek borç üstte.
- **Ayarlar:** fiyat listesi (zam yalnızca yeni paketleri etkiler), gelinmeyen
  seansın paketten düşüp düşmeyeceği (varsayılan: düşmez).

## Ücret kuralları

- Paketler seans bazlıdır, süre sınırı yoktur. Satış anındaki fiyat saklanır.
- Seans "yapıldı" olunca çocuğun en eski, yeri olan paketinden düşer; paket
  yoksa güncel tek seans fiyatı yazılır. Değerlendirme, başlangıç paketine dahildir.
- Bakiye = paketler + paket dışı ücretler − ödemeler.

## Veli portalından aktarım (tek seferlik)

1. Uygulamanın veritabanını yedekle (Mac: uygulama kapalıyken
   `~/Library/Containers/<uygulama>/Data/Documents/merve_asistan.sqlite`).
2. Supabase → SQL Editor → `tools/portal_export.sql` dosyasının tamamını
   yapıştır → Run. Sorgu yalnızca okur.
3. Sonucu **Download CSV** ile indir.
4. Uygulamada Ayarlar → **Veli portalından içe aktar** → dosyayı seç.
   Önizlemeyi kontrol et, **Aktar**.
5. İndirilen dosyada sağlık bilgisi var: aktardıktan sonra sil.

Kimlikler portalla aynıdır; aynı dosya tekrar yüklenirse yalnızca yeni
kayıtlar eklenir. Her yeni çocuğun bakiyesi portaldakiyle tutmazsa hiçbir
şey yazılmaz. Ev programı, içerikler ve mesajlar aktarılmaz.
