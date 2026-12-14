# ERIS — Gizlilik Politikası (Privacy Policy)
**Son Güncelleme:** 14 Aralık 2026  
**Uygulama Adı:** Eris (macOS & iOS)  
**Geliştirici:** AlfaGo Lab  
**İletişim:** support@alfagolab.com

---

## 1. Giriş
AlfaGo Lab ("biz", "bizim"), kullanıcılarımızın gizliliğine en yüksek derecede saygı duyar. Eris uygulaması, verilerinizi mümkün olduğunca cihazınızda tutacak ve dışarı çıkan her şeyi açıkça söyleyecek şekilde tasarlanmıştır. Bu Gizlilik Politikası, uygulamayı kullandığınızda verilerinizin nasıl işlendiğini, korunduğunu ve haklarınızı açıklar.

## 2. Toplanan ve İşlenen Veriler

### a. Ses Verileri ve Konuşma Tanıma
- **Kullanım Amacı:** Sesli komutlarınızı çözümlemek ("Hey Eris", push-to-talk) ve Eris ile doğal sesli diyalog kurabilmeniz içindir.
- **İşleme Biçimi:** Ses tanıma işlemi Apple'ın yerel Speech Framework (`SFSpeechRecognizer`) ve ses altyapısı (`AVAudioEngine`) üzerinden gerçekleştirilir. Ses kayıtlarınız sunucularımızda ASLA depolanmaz veya saklanmaz.

### b. Takvim Verileri (EventKit)
- **Kullanım Amacı:** Günün ajandasını sesli brifing olarak okumak ve yalnızca sizin açık onayınızla yeni etkinlik kaydetmek.
- **İşleme Biçimi:** Takvim verileri tamamen cihazınızda (on-device) okunur. Hiçbir takvim içeriği üçüncü şahıslara veya reklam ağlarına iletilmez.

### c. Kişisel Hafıza ve Notlar (SQLite)
- **Kullanım Amacı:** Kaydettiğiniz notları, fiyatları, fikirleri ve tercihlerinizi saklamak.
- **İşleme Biçimi:** Hafıza kayıtları cihazınızda bir SQLite veritabanında tutulur. Bu veritabanı uygulama tarafından ayrıca şifrelenmez; iPhone'da iOS veri koruması, Mac'te FileVault açıksa disk şifrelemesi ile korunur. Cihazlar arası eşitleme için Apple'ın iCloud Key-Value deposu (`NSUbiquitousKeyValueStore`) kullanılır; bu veriler Apple'ın iCloud güvenlik kurallarına tabidir ve uçtan uca şifreli değildir.

### d. Kasa Belgeleri
- **Kullanım Amacı:** Kimlik, sözleşme, garanti gibi belgelerin bilgilerini ve bitiş tarihlerini takip etmek.
- **İşleme Biçimi:** Kasa kayıtları yalnızca cihazınızda, Keychain'de tutulan bir anahtarla AES-GCM ile şifrelenmiş bir dosyada saklanır ve iCloud'a eşitlenmez. Kasa ekranı Face ID, Touch ID veya cihaz parolası ile açılır.

### e. Yapay Zekâ İşleme
- **Kullanım Amacı:** Sohbet yanıtları üretmek.
- **İşleme Biçimi:** Ayarlarda seçtiğiniz sağlayıcıya (varsayılan Google Gemini; isteğe bağlı OpenAI, Anthropic, OpenRouter, Groq ve diğerleri) mesajınız, son sohbet geçmişiniz ve Eris'in eklediği bağlam (hafıza notlarınız, takvim özetiniz, açık işleriniz) HTTPS ile gönderilir. Bir bulut sağlayıcısına ilk kez veri gönderilmeden önce uygulama açık onayınızı ister. Gönderilen verilerin nasıl saklandığı ve kullanıldığı o sağlayıcının kendi politikasına bağlıdır. Yerel sağlayıcı (Ollama, LM Studio) seçerseniz veriler cihazınızdan veya kendi ağınızdan çıkmaz.

### f. Hava Durumu, Piyasa ve Web Araması
- **Hava durumu:** Ayarlarda seçtiğiniz şehrin koordinatları Open-Meteo'ya gönderilir. Cihaz konumunuz (GPS) kullanılmaz.
- **Piyasa verileri:** Döviz kurları open.er-api.com'dan, Bitcoin fiyatı CoinGecko'dan alınır; bu isteklerde kişisel veri gönderilmez.
- **Web araması:** Sorunuz web bağlamı gerektirdiğinde sorgu metni DuckDuckGo'ya gönderilir.

### g. Sohbet Geçmişi
- Son 300 mesaj cihazınızda bir dosyada saklanır ve uygulama yeniden açıldığında geri yüklenir.

## 3. Takip (Tracking) ve Çerezler
- Eris **hiçbir kullanıcı takip teknolojisi (IDFA, üçüncü taraf reklam izleyicileri) KULLANMAZ**.
- Apple Privacy Manifest (`PrivacyInfo.xcprivacy`) dosyamızda `NSPrivacyTracking: false` olarak tescil edilmiştir.

## 4. Kullanıcı Hesabı
- Eris'i kullanmak için bir hesap açmanız gerekmez.
- Varsayılan sağlayıcı için uygulamaya gömülü, günlük kotalı bir anahtar kullanılabilir; dilerseniz kendi API anahtarınızı girebilirsiniz.

## 5. Veri Güvenliği
- Tüm dış iletişim HTTPS/TLS ile şifrelenir.
- API anahtarları Apple Keychain'de saklanır.
- Kasa belgeleri cihazda AES-GCM ile şifrelenir; anahtar Keychain'de durur ve cihazdan çıkmaz.

## 6. Çocukların Gizliliği
Eris 4+ yaş derecelendirmesine uygundur ve çocuklardan bilerek herhangi bir kişisel veri toplamaz.

## 7. İletişim & Haklarınız
Hafıza kayıtlarınızı ve kasa belgelerinizi uygulama içinden dilediğiniz an silebilirsiniz. Bulut sağlayıcısına gönderilmiş veriler için o sağlayıcının silme süreçleri geçerlidir. Her türlü soru için:  
📧 **E-posta:** support@alfagolab.com  
🌐 **Web:** https://alfagolab.com
