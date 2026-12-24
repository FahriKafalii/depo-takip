# Depo Takip

Depo Takip, küçük depolarda ürün bakiyesini, mal giriş ve çıkışını ve düzeltmeleri tek bir Android cihazda izlemek için geliştirilmiş Türkçe bir uygulamadır. Temel işlevler çevrimdışı çalışır. Kurulumdan sonra ürün kataloğu boştur.

## Ekran görüntüleri

Uygulamanın koyu görünümünden alınan bu önizlemelerde örnek veriler kullanılmıştır.

<p>
  <img src="assets/screenshots/ana-sayfa.png" alt="Ana sayfa ve güncel stok listesi" width="23%">
  <img src="assets/screenshots/mal-girisi.png" alt="Mal girişi ve işlem sonrası stok önizlemesi" width="23%">
  <img src="assets/screenshots/islem-gecmisi.png" alt="Mal giriş ve çıkış işlemlerinin geçmişi" width="23%">
  <img src="assets/screenshots/ayarlar.png" alt="Ayarlar, yedekleme ve CSV dışa aktarma" width="23%">
</p>

## Android kurulumu

**[Depo Takip 1.0.3 APK’yı indir](https://github.com/FahriKafalii/depo-takip/releases/download/v1.0.3/depo-takip-1.0.3.apk)** · [Sürüm notları](https://github.com/FahriKafalii/depo-takip/releases/tag/v1.0.3)

Android 7.0 ve üzeri gerekir. APK’yı telefonda açıp **Yükle** seçeneğine dokunun. Android izin isterse dosyayı açan uygulamaya kurulum izni verin. Önceki imzalı sürüm yüklüyse uygulamayı kaldırmadan **Güncelle** seçeneğini kullanın.

## Özellikler

- Ürün ekleme, düzenleme, arşivleme ve düşük stok uyarılı pano
- Anlık stok önizlemesi ve isteğe bağlı kişi ile açıklama alanları olan mal giriş ve çıkışı
- Aranabilir hareket geçmişi, ürün, hareket türü ve tarih filtreleri ile onaylı ters kayıt
- Android dosya seçicisiyle tam yedek, doğrulamalı geri yükleme ve stok ile hareket geçmişi için CSV
- Koyu varsayılan görünüm, isteğe bağlı açık tema, dört sekmeli gezinme ve yerel Inter yazı tipi

## Mimari ve veri bütünlüğü

Flutter ve Material 3 arayüzü, Riverpod ile yerel SQLite hizmetlerine bağlanır. Android'de sqflite kullanılır. Otomatik SQLite testleri sqflite_common_ffi üzerinden çalışır.

Bakiye değiştirilemeyen hareket geçmişinden hesaplanır. Ölçekli tamsayılar, stok kontrolüyle eklemeyi birleştiren SQLite işlemi ve benzersiz işlem kimlikleri birlikte kesin miktar, negatif stok engeli ve güvenli yeniden gönderim sağlar. Düzeltme özgün kaydı korur ve karşıt yönde bir hareket oluşturur.

## Yedekleme ve güvenlik

Yedekler sürüm, UTC zamanı, SHA-256 bütünlük özeti ve tam hareket geçmişi içerir. Geri yükleme, dosyayı ayrı bir SQLite veritabanında doğrular. Uygulama mevcut veriyi değiştirirken önce bir yerel güvenlik kopyası alır. CSV, Türkçe karakterleri ve kesin miktarları korur, formül olarak yorumlanabilecek metin hücrelerini güvenli biçimde yazar.

Yedekler ve CSV dosyaları şifrelenmez. Cihaz kaybına karşı yedekleri Android dosya seçicisiyle cihaz dışında, güvenli bir konuma kaydedin. Depo verisi, yedekler, imzalama materyali ve oluşturulan APK dosyaları kaynak denetimine dahil edilmez.

## Geliştirme ortamı

Doğrulanan ortam Flutter 3.50.2, Dart 3.14.2, JDK 21, Android SDK 36, Build-Tools 36.0.0 ve NDK 28.2.13676358 kullanır. Platform-Tools ve Command-line Tools da gereklidir. Android araç zinciri ve lisanslar `flutter doctor -v` ile denetlenebilir. [Flutter ve Android kurulum kılavuzu](https://docs.flutter.dev/platform-integration/android/setup)

## Yerel doğrulama

```sh
flutter pub get
dart format .
flutter analyze
flutter test
flutter build apk --debug
```

Debug APK `build/app/outputs/flutter-apk/app-debug.apk` altında oluşur. Yayın APK’sı için `flutter build apk --release` öncesinde depo dışında korunan aynı yayın anahtarıyla dört `DEPO_TAKIP_RELEASE_*` imzalama değişkeni sağlanır. Yayın çıktısı `build/app/outputs/flutter-apk/app-release.apk` yolundadır.

Uygulamayı bir Android cihazda veya emülatörde başlatmak için `flutter run` kullanın.

## Durum ve sınırlar

V1.0.3 için imzalı Android yayın APK’sı doğrulandı. 73 otomatik test stok bütünlüğünü, form davranışını, hareket düzeltmeyi, geri yüklemeyi, CSV biçimini ve erişilebilirliği kapsar. Uygulama gerçek cihazda denendi, şu an yaklaşık 5 kişi kullanıyor. Yedekleme kullanıcı tarafından başlatılır. Uygulama tek cihazda çalışır.
