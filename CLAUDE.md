# Proje kuralları

Merve'nin yerel asistan uygulaması (Flutter, macOS + iOS; Windows desteği yok). Ayrıntı: README.md.
Veli portalı ayrı repodadır (mervesecildisonmez/platform); şema adları onunla uyumlu tutulur.

## Mutlak kurallar

1. **Gerçek veri repoya girmez.** Çocuk, veli, seans, ödeme verisi, ekran görüntüsü, döküm. Test verisi uydurmadır.
2. **Yapay zekâya en az veri gider.** Çocuk adıyla anılır (13 Aralık 2026'da kod kuralı kaldırıldı); yaş aralığı, durum, hesap özeti ve seans notları gidebilir. Doğum tarihi, okul, veli adı ve telefon gönderilmez.
3. **Asistan veriyi doğrudan değiştirmez.** Her değişiklik önce "bekleyen değişiklik" olur, Merve onaylayınca uygulanır.
4. **WhatsApp botu yok.** Mesajlar Merve'nin kendi WhatsApp'ında hazır metin olarak açılır, gönder tuşuna Merve basar.
5. **SPM-P madde metinleri repoya girmez** (telifli ölçek, repo herkese açık olabilir); yalnızca madde numarası ve puanlar.
6. Şema değişikliği = `schemaVersion` artışı + migration + test.

## Kodlama ilkeleri

[andrej-karpathy-skills](https://github.com/multica-ai/andrej-karpathy-skills) ilkelerinden uyarlandı.

1. **Önce düşün.** Varsayımları yaz. Bir istek birden fazla şekilde okunabiliyorsa seçenekleri göster ve daha basit bir yol varsa söyle. Emin olmadığın yerde dur ve sor.
2. **Önce sadelik.** Sorunu çözen en az kodu yaz. İstenmemiş özellik, tek yerde kullanılan soyutlama, istenmemiş ayar ya da olamayacak durumlar için hata yakalama ekleme. Merve'nin ekranı da aynı kurala uyar: bir işi en az dokunuşla bitir.
3. **Cerrahi değişiklik.** Yalnızca işin gerektirdiği yere dokun. Yandaki kodu yeniden düzenleme ya da biçimlendirme, mevcut stile uy. İlgisiz ölü kod görürsen silme, söyle. Sadece kendi değişikliğinin boşta bıraktığı import ve fonksiyonları kaldır.
4. **Hedefe göre yürüt.** İşi doğrulanabilir hedeflere çevir: hata düzeltmeden önce onu yakalayan testi yaz. Çok adımlı işte her adımın nasıl doğrulanacağını baştan yaz, kontroller geçene kadar devam et.

## Dil ve erişilebilirlik

- Arayüz Türkçe; kod ve tablo adları İngilizce veya ASCII Türkçe.
- Her dokunulabilir öğe etiketli, klavyeyle kullanılabilir, yeterli kontrast.
- Material için `package:material_ui/material_ui.dart` kullanılır (`flutter/material.dart` bu Flutter sürümünde kullanımdan kalktı).

## Komutlar

```bash
dart run build_runner build
flutter analyze && flutter test
```
