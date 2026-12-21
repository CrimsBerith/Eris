# Eris — App Store Connect metinleri

App Store Connect'e kopyalanacak ad, açıklama, anahtar kelime, inceleme notu ve gizlilik etiketi.
Metinler uygulamanın bugün yaptığı işe göre yazıldı; yeni özellik eklendiğinde burası da güncellenmeli.

---

## Temel bilgiler

| Alan | Değer |
|---|---|
| Bundle ID | `com.alfagolab.eris` (iOS ve macOS, Universal Purchase) |
| Birincil kategori | Üretkenlik (Productivity) |
| İkincil kategori | Yaşam Tarzı (Lifestyle) |
| Yaş derecelendirmesi | 4+ |
| Telif | 2026 AlfaGo Lab |
| Gizlilik politikası URL | `https://alfagolab.com/eris/privacy` (yayına almadan önce adres çalışır olmalı) |
| Destek URL | `https://alfagolab.com/eris/support` |
| Platformlar | iPhone (iPad yok, v1.1'e kaldı), Mac |

---

## Türkçe (tr)

**Ad (en fazla 30):** `Eris: Kişisel Asistan` (21)

**Alt başlık (en fazla 30):** `Sesli asistan, not ve ajanda` (28)

**Anahtar kelimeler (en fazla 100, virgülle):**

```text
asistan,sesli,yapay zeka,not,ajanda,takvim,brifing,liste,hatırlatma,gemini,chatgpt,claude
```

**Tanıtım metni (en fazla 170):**

```text
Sabah brifingin, notların ve ajandan tek yerde. Eris konuşarak çalışır, kendi seçtiğin yapay zekâyla yanıt verir ve onayın olmadan hiçbir şey kaydetmez.
```

**Açıklama:**

```text
Eris, sesle ve yazıyla çalışan kişisel asistanındır. Gününü özetler, söylediklerini not alır, takvimine etkinlik hazırlar ve listelerini takip eder. Kaydetmek ve takvime yazmak her zaman senin onayınla olur.

SESLE KONUŞ
• "Hey Eris" ile ya da mikrofona dokunarak konuş; Eris yanıtını sesli okur.
• Beş farklı ses tonu arasından seç.
• Mac'te global kısayolla (varsayılan ⌘⇧E) her uygulamanın üstünden konuş.

GÜNÜN BRİFİNGİ
• Takvimin, hava durumu ve önemli notların tek bir sesli özette.
• Brifing saatini kendin seçersin.

NOTLAR VE KASA
• Fiyatlar, kararlar ve fikirler kategorilere ayrılmış notlara dönüşür.
• Kimlik, sözleşme ve garanti gibi belgeler kasada, Face ID ile açılır ve cihazda şifreli tutulur; bitiş tarihleri yaklaşınca Eris hatırlatır.

LİSTELER VE AÇIK İŞLER
• Seyahat, ev ve alışveriş için yaşayan listeler.
• Konuşmalarda söz verdiğin ama bitirmediğin işler tek listede.
• Günlük alışkanlıklar ve hedefler.

YAPAY ZEKÂ SENİN SEÇİMİN
• Google Gemini, OpenAI, Anthropic Claude, Mistral, Groq, DeepSeek, xAI, OpenRouter ve diğerleri; kendi API anahtarını bağla.
• Kendi bilgisayarındaki modeli (Ollama, LM Studio) de kullanabilirsin; o zaman mesajların ağından çıkmaz.
• Bir sağlayıcı yanıt vermezse Eris sıradakine geçer.

GİZLİLİK
• Bulut yapay zekâya ilk kez veri gitmeden önce hangi sağlayıcıya ne gittiğini söyler, onayını ister.
• API anahtarların Apple Keychain'de saklanır.
• Reklam ve takip yok, hesap açman gerekmez.

Arayüz Türkçe ve İngilizce.
```

---

## English (en-US)

**Name (max 30):** `Eris: Personal Assistant` (24)

**Subtitle (max 30):** `Voice assistant, notes, agenda` (30)

**Keywords (max 100):**

```text
assistant,voice,ai,notes,agenda,calendar,briefing,checklist,reminder,gemini,chatgpt,claude
```

**Promotional text (max 170):**

```text
Your morning briefing, notes and agenda in one place. Eris works by voice, answers with the AI you choose and never saves anything without your approval.
```

**Description:**

```text
Eris is a personal assistant you talk to or type to. It sums up your day, turns what you say into notes, drafts calendar events and keeps track of your lists. Saving and adding to your calendar always waits for your approval.

TALK TO IT
• Say "Hey Eris" or tap the mic; Eris reads its reply aloud.
• Pick from five voice tones.
• On Mac, use a global shortcut (⌘⇧E by default) from any app.

DAILY BRIEFING
• Your calendar, the weather and key notes in one spoken summary.
• You choose the briefing time.

NOTES AND VAULT
• Prices, decisions and ideas become categorized notes.
• IDs, contracts and warranties live in the vault, unlocked with Face ID and encrypted on device; Eris reminds you before they expire.

LISTS AND OPEN LOOPS
• Living lists for travel, home and shopping.
• Things you promised but haven't finished, in one list.
• Daily habits and goals.

YOUR CHOICE OF AI
• Google Gemini, OpenAI, Anthropic Claude, Mistral, Groq, DeepSeek, xAI, OpenRouter and more: connect your own API key.
• Or use a model on your own computer (Ollama, LM Studio) so your messages stay on your network.
• If one provider doesn't answer, Eris moves to the next.

PRIVACY
• Before anything goes to a cloud AI for the first time, Eris tells you which provider gets what and asks first.
• Your API keys are stored in Apple Keychain.
• No ads, no tracking, no account needed.

Available in English and Turkish.
```

---

## App Review notları (İngilizce, App Store Connect > App Review Information)

```text
Thank you for reviewing Eris.

No account or login is needed.

AI CHAT: Eris answers with an AI provider the user chooses. To test without setting one up, open the Settings tab > AI Provider, choose Google Gemini and paste this test key:
<SINAMA ANAHTARI BURAYA — günlük kotalı, yalnız inceleme için>
Before the first message is sent to a cloud provider, the app shows a consent screen; tap "Approve and send".

TRY: "What does my day look like?", "Save a note: dentist on Friday", "Add a meeting tomorrow at 10".
Saving notes and calendar events always shows an approval card first.

PERMISSIONS: Microphone and Speech Recognition for voice input; Calendars to read the agenda and add events only after approval; Notifications for the daily briefing. The vault uses Face ID / device passcode.

Contact: support@alfagolab.com
```

> İnceleme notundaki anahtarı Kans girer: günlük kotası düşük, yalnız inceleme için ayrı bir anahtar. Apple'ın cihaz üstü modeli (Karar 1) eklendiğinde bu adım gereksiz olur.

---

## App Privacy (gizlilik etiketi)

**Do you or your third-party partners collect data from this app?** Yes

| Veri türü | Ne gidiyor, nereye | Amaç | Kullanıcıya bağlı | Takip |
|---|---|---|---|---|
| User Content › Other User Content | Sohbet mesajları, ilgili notlar ve takvim özeti, kullanıcının seçtiği yapay zekâ sağlayıcısına | App Functionality | No | No |
| Search History | Web bağlamı gereken sorular DuckDuckGo'ya | App Functionality | No | No |

Toplanmayanlar: ses kaydı (konuşma tanıma Apple Speech ile, Eris sesi saklamaz), konum (hava için kullanıcının seçtiği şehir gider, cihaz konumu kullanılmaz), takvim içeriği (cihazda okunur; yalnız yapay zekâ bağlamına giren özet yukarıdaki satırda), kişiler, sağlık, finans.

**Tracking:** No.

> Kullanıcı yalnız yerel sağlayıcı (Ollama, LM Studio) seçerse ilk satır geçerli olmaz; etiket en geniş kullanımı kapsayacak şekilde doldurulur.

---

## Ekran görüntüleri

- iPhone 6.9" (1320 × 2868): Actions > **Mağaza ekran görüntüleri** > Run workflow, sonra `screenshots` ekini indir. Türkçe ve İngilizce, dörder görüntü (Sohbet, Bugün, Listeler, Notlar). Örnek sohbet genel kullanımı gösterir.
- Mac (2880 × 1800 ya da 1440 × 900): şimdilik elle; ana pencere kenar çubuğu açıkken, Sohbet ve Kasa bölümleri.
- `docs/screenshots/` klasöründeki eski görüntüler eski arayüzü gösteriyor; mağazaya yüklenmemeli.
