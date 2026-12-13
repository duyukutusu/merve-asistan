# Merve Asistan

Ergoterapist Merve Seçildi Sönmez'in günlük işlerini (takvim, aile belgeleri,
paket ve ödeme takibi; ileride ev ödevi programı ve asistan) yöneten yerel
uygulama. Flutter ile yazılır; macOS, iOS ve Windows. İleride Android ve web.

Veriler cihazda SQLite'ta durur (drift). Sunucu yoktur. Dosya, buluta
eşitlenmeyen uygulama klasöründedir (Belgeler değil; OneDrive/iCloud'a gitmez).

## Çalıştırma (Mac)

```bash
flutter pub get
flutter run -d macos          # Mac uygulaması
flutter run -d <iphone-id>    # iPhone (Xcode + Apple Geliştirici hesabı gerekir)
```

## Çalıştırma (Windows)

Bir kez kurulum:

1. [Git for Windows](https://git-scm.com/download/win) kurun.
2. [Visual Studio 2022 Community](https://visualstudio.microsoft.com/) kurun; kurulumda **"Desktop development with C++"** iş yükünü seçin.
3. [Flutter SDK](https://docs.flutter.dev/get-started/install/windows/desktop) zip'ini `C:\src\flutter` içine açın ve `C:\src\flutter\bin` yolunu PATH'e ekleyin.
4. Ayarlar → Sistem → Geliştiriciler için → **Geliştirici Modu**'nu açın (eklentiler sembolik bağlantı ister).
5. Yeni bir PowerShell açıp `flutter doctor` çalıştırın; "Windows" ve "Visual Studio" satırları yeşil olmalı.

Sonra:

```powershell
git clone https://github.com/duyukutusu/merve-asistan
cd merve-asistan
flutter pub get
flutter run -d windows
```

Windows'ta sesli komut için Windows'un kendi dikte özelliği kullanılır: metin kutusuna tıklayıp **Win + H**.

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

## Asistan (sesli komut)

Açılış ekranı. Merve konuşur (Mac/iPhone: **Konuş** tuşu; Windows: **Konuş** ya da metin
kutusunda **Win + H**) ya da yazar, **Gönder**'e basar (Ctrl/⌘ + Enter).

1. Cümledeki çocuk adları cihazda koda çevrilir (`Ali` → `C-001`, kayıtsız ad → `KISI-1`).
2. Claude (`claude-opus-5-5`) komutu araç çağrılarına böler. Yazma araçları yalnızca
   öneri üretir; okuma araçları (randevu listesi, çocuk özeti) kimliksiz veri döner.
3. Öneriler onay listesinde görünür; Merve **Onayla** deyince uygulanır.

API anahtarı: Ayarlar → Claude API anahtarı (işletim sisteminin güvenli deposunda saklanır).
Geliştirmede `ANTHROPIC_API_KEY` ortam değişkeni de okunur.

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
2. Sonra yan menünün altındaki ⟳ düğmesi ya da aynı satır tek tıkla eşitler.
   **Uygulama açılınca eşitle** açılırsa her açılışta sessizce eşitler.

Portaldan gelen çocuk, seans, ödeme ve sağlık kayıtları portaldakiyle aynı
yapılır, portalda silinenler uygulamadan da silinir. Uygulamada açılan
kayıtlara ve portalda olmayan alanlara (çocuk kodu, okul, paket, belge,
makbuz no, notun "Portaldan:" dışındaki satırları) dokunulmaz. Portaldan
gelmiş bir kaydı uygulamada değiştirmek bir sonraki eşitlemede geri alınır.
Portala hiçbir şey yazılmaz; istekler yalnızca okuma (`select`) yapar.

## Veli portalından aktarım (dosyayla, tek seferlik)

1. Uygulama kapalıyken veritabanını yedekle (Mac:
   `~/Library/Containers/<uygulama>/Data/Library/Application Support/<uygulama>/merve_asistan.sqlite`,
   Windows: `%LOCALAPPDATA%\merve_asistan\merve_asistan.sqlite`).
2. Supabase → SQL Editor → `tools/portal_export.sql` dosyasının tamamını
   yapıştır → Run. Sorgu yalnızca okur.
3. Sonucu **Download CSV** ile indir.
4. Uygulamada Ayarlar → **Veli portalından içe aktar** → dosyayı seç.
   Önizlemeyi kontrol et, **Aktar**.
5. İndirilen dosyada sağlık bilgisi var: aktardıktan sonra sil.

Denemek için: aynı ekrandan `tools/deneme-verisi.json` seçilirse 3 uydurma
danışan (randevular, ödemeler, bir sağlık kaydı) yüklenir.

Kimlikler portalla aynıdır; aynı dosya tekrar yüklenirse yalnızca yeni
kayıtlar eklenir. Her yeni çocuğun bakiyesi portaldakiyle tutmazsa hiçbir
şey yazılmaz. Ev programı, içerikler ve mesajlar aktarılmaz.
