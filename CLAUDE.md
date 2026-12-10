# Proje kuralları

Merve'nin yerel asistan uygulaması (Flutter, macOS + iOS). Ayrıntı: README.md.
Veli portalı ayrı repodadır (mervesecildisonmez/platform); şema adları onunla uyumlu tutulur.

## Mutlak kurallar

1. **Gerçek veri repoya girmez.** Çocuk, veli, seans, ödeme verisi, ekran görüntüsü, döküm. Test verisi uydurmadır.
2. **Yapay zekâya kimlik gitmez.** Bir yapay zekâ servisine giden her girdi yalnızca çocuk kodunu (`C-014`) ve yaş aralığını içerir; ad, doğum tarihi, okul, veli adı, telefon asla. Ad, yanıt döndükten sonra cihazda yerleştirilir.
3. **Asistan veriyi doğrudan değiştirmez.** Her değişiklik önce "bekleyen değişiklik" olur, Merve onaylayınca uygulanır.
4. **WhatsApp botu yok.** Mesajlar Merve'nin kendi WhatsApp'ında hazır metin olarak açılır, gönder tuşuna Merve basar.
5. **SPM-P madde metinleri repoya girmez** (telifli ölçek, repo herkese açık olabilir); yalnızca madde numarası ve puanlar.
6. Şema değişikliği = `schemaVersion` artışı + migration + test.

## Dil ve erişilebilirlik

- Arayüz Türkçe; kod ve tablo adları İngilizce veya ASCII Türkçe.
- Her dokunulabilir öğe etiketli, klavyeyle kullanılabilir, yeterli kontrast.
- Material için `package:material_ui/material_ui.dart` kullanılır (`flutter/material.dart` bu Flutter sürümünde kullanımdan kalktı).

## Komutlar

```bash
dart run build_runner build
flutter analyze && flutter test
```
