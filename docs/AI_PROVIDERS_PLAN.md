# Eris — Çoklu Yapay Zekâ Sağlayıcısı: Derin Plan ve Uygulama Notları

> Hedef: Eris'in herhangi bir yapay zekâ API'siyle sorunsuz çalışması, mevcut özelliklerin
> hatasız olması ve yeni özelliklerin eklenmesi. Bu belge mimariyi, kararları, test
> stratejisini ve sonraki adımları anlatır.

## 1. Başlangıç Durumu (Analiz)

- Tüm sohbet `GeminiClient` üzerinden **yalnızca Google Gemini**'ye gidiyordu; model kimlikleri
  (`gemini-1.5-*`, `gemini-2.0-flash`) emekliye ayrılmış/ayrılmak üzereydi.
- Sağlayıcı değiştirmek için kod değişikliği gerekiyordu; ayar ekranı "API anahtarı gerekmez" diyordu.
- Yanıtlar tek parça geliyordu (akış yok), durdurma düğmesi yoktu.

### Bulunan hatalar

| # | Hata | Etki | Çözüm |
|---|------|------|-------|
| 1 | Uygulama kullanıcı mesajını geçmişe ekledikten sonra geçmişi gönderiyor, istemci aynı mesajı bir kez daha ekliyordu | Model her soruyu **iki kez** görüyordu | Geçmiş mesaj eklenmeden önce alınıyor + servis son kopyayı otomatik atıyor |
| 2 | Geçmiş asistanın "Eris hazır" selamıyla başlıyordu | Claude/Gemini "ilk mesaj user olmalı" kuralını ihlal | Normalizer baştaki asistan mesajlarını atıyor |
| 3 | "Hata: …" mesajları geçmişe gidiyordu | Model kendi hata metinlerini bağlam sanıyordu | `Message.isError` alanı; hatalar geçmişe gönderilmiyor |
| 4 | Ardışık aynı rol mesajları | Gemini/Claude 400 döndürebiliyor | Aynı roller birleştiriliyor |
| 5 | Geçmiş sınırsızdı | Uzun sohbette bağlam taşması | Karakter bütçesi (varsayılan 48k), en eskiden kırpılıyor |
| 6 | 15 sn istek zaman aşımı | Uzun yanıtlar yarıda kesiliyordu | 90 sn istek / 300 sn kaynak |
| 7 | 401'de "internet bağlantınızı kontrol edin" | Yanıltıcı | Türkçe, nedenine özel hata mesajları (`AIError`) |
| 8 | Paylaşılan `selectedModel` değişkeni | Eşzamanlı isteklerde veri yarışı | Ayarlar kilitli `AIProviderStore`'da |
| 9 | Açık iş / niyet çıkarımı istekten **önce** çalışıyordu | Başarısız isteklerde de kayıt oluşuyordu | Yalnızca başarılı yanıttan sonra |
| 10 | Sohbet temizlenince devam eden istek iptal edilmiyordu | Temizlenmiş sohbete eski yanıt düşüyordu | `clearChat` → `stopGenerating()` |
| 11 | Mac açıklama metni yalnızca `.flash`'i kontrol ediyordu | Yanlış açıklama | Ekran yeniden yazıldı |
| 12 | Yerel sunucular (Ollama/LM Studio) için ATS izni yoktu | `http://localhost` engelleniyordu | `NSAllowsLocalNetworking` (+ iOS yerel ağ açıklaması) |

## 2. Mimari

```
Uygulama (ErisIOSState / ErisMacState)
        │  streamReply(prompt, history)
        ▼
ErisAIService ── güvenlik filtresi → bağlam (sistem istemi, web) → normalizasyon
        │        → yeniden deneme → yedek zinciri → <think> filtresi → kota
        ▼
AIChatProvider (protokol)
   ├── GeminiProvider            (generateContent / streamGenerateContent?alt=sse)
   ├── AnthropicProvider         (/v1/messages, SSE olayları)
   └── OpenAICompatibleProvider  (/chat/completions)
          OpenAI · Azure OpenAI · OpenRouter · Groq · DeepSeek · Mistral · xAI ·
          Together · Ollama · LM Studio · herhangi bir OpenAI uyumlu sunucu
        │
        ▼
AIHTTPTransport (URLSession; testlerde sahte)
```

Dosyalar (`Packages/ErisCore/Sources/ErisCore/AI/`):

- `AITypes.swift` — sağlayıcı türleri, istek/yanıt tipleri, `AIError`.
- `AIHTTPTransport.swift` — ağ katmanı, SSE ayrıştırma, ortak istek yürütücüleri.
- `Providers/*` — üç protokol ailesi.
- `AIConversationNormalizer.swift` — geçmiş temizliği ve `<think>` filtresi.
- `AIProviderStore.swift` — profiller, kalıcılık, anahtar çözümü.
- `ErisAIService.swift` — orkestrasyon.
- `Views/AIProviderSettingsView.swift` — iOS + macOS ortak ayar ekranı.

`GeminiClient` geriye dönük uyumluluk için ince bir köprü olarak duruyor.

## 3. Yapılandırma ve Anahtarlar

**Anahtarlar asla koda veya UserDefaults'a yazılmaz.** Çözüm sırası (profil başına):

1. Uygulama içinden girilen anahtar → Keychain (`ai_provider_key_<profil-id>`) — kota yok.
2. (Yalnız OpenAI) Nöral ses için girilmiş OpenAI anahtarı.
3. `ErisAppConfig.developerApiKeys[...]` / `developerApiKey` (geliştirici, boş bırakılması önerilir).
4. Info.plist (ör. `ANTHROPIC_API_KEY`) — xcconfig ile doldurulabilir.
5. Ortam değişkeni (Xcode Scheme → Environment).

3–5 "paylaşılan geliştirici anahtarı" sayılır ve mevcut günlük kota (`ErisRateLimiter`) uygulanır.
Yerel sağlayıcılar anahtar istemez.

Ortam değişkenleriyle varsayılan sağlayıcı seçimi (ilk açılışta):

| Değişken | Örnek |
|---|---|
| `ERIS_AI_PROVIDER` | `anthropic`, `openai`, `openrouter`, `groq`, `ollama`, … |
| `ERIS_AI_MODEL` | `claude-sonnet-5-5`, `gpt-5-mini`, `llama3.2` |
| `ERIS_AI_BASE_URL` | `http://192.168.1.20:11434/v1` |
| `<SAĞLAYICI>_API_KEY` | `GEMINI_API_KEY`, `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `OPENROUTER_API_KEY`, `GROQ_API_KEY`, `DEEPSEEK_API_KEY`, `MISTRAL_API_KEY`, `XAI_API_KEY`, `TOGETHER_API_KEY`, `AZURE_OPENAI_API_KEY`, `ERIS_AI_API_KEY` |

Eski sürümde girilmiş özel Gemini anahtarı ilk açılışta otomatik olarak Gemini profiline taşınır.

## 4. Sağlayıcı Farkları (ve nasıl ele alındığı)

| Konu | Gemini | Anthropic | OpenAI uyumlu |
|---|---|---|---|
| Kimlik doğrulama | `x-goog-api-key` | `x-api-key` + `anthropic-version` | `Authorization: Bearer` (Azure: `api-key`) |
| Sistem istemi | `systemInstruction` | üst düzey `system` | `role: system` mesajı |
| Asistan rolü | `model` | `assistant` | `assistant` |
| Token sınırı | `generationConfig.maxOutputTokens` | `max_tokens` (zorunlu) | `max_tokens`; OpenAI/Azure: `max_completion_tokens` |
| Sıcaklık | isteğe bağlı | yeni modeller reddedebilir → **yalnızca açıkça ayarlanırsa** gönderilir | aynı |
| Akış | SSE, her olay tam `GenerateContentResponse` | SSE `content_block_delta`, `message_stop` | SSE `choices[].delta`, `[DONE]` |
| Düşünme içeriği | `thought: true` parçaları atlanır | yalnızca `text` blokları | `<think>…</think>` filtrelenir |
| Güvenlik engeli | `blockReason`, `SAFETY` vb. | `stop_reason: refusal` | `content_filter`, `refusal` |

## 5. Hata Yönetimi

- `AIError` tüm hataları tek tipte toplar; Türkçe, kullanıcıya ne yapacağını söyleyen mesajlar.
- **Yeniden deneme**: 429, 5xx (529 dahil), ağ ve zaman aşımı → üstel bekleme (1 sn, 2 sn; `Retry-After`'a uyulur, en fazla 8 sn).
- **Yedek zinciri**: aktif profil başarısız olursa, ayarlarda açıksa sıradaki etkin profillere geçilir.
  Güvenlik filtresi, içerik engeli, kota ve iptal durumlarında yedeğe geçilmez.
  Yanıt akmaya başladıktan sonra hata olursa yedeğe geçilmez (yanıt ikiye bölünmesin); yarım metin korunur.
- Tüm sağlayıcılar başarısızsa, her birinin nedeni listelenir.

## 6. Yeni Özellikler

1. **13 sağlayıcı ön ayarı** + herhangi bir OpenAI uyumlu sunucu (özel taban adres).
2. **Birden çok profil**: aynı sağlayıcıdan farklı modeller, tek dokunuşla aktif yapma.
3. **Akışlı yanıt**: metin yazılırken baloncukta görünür (ayardan kapatılabilir).
4. **Durdur düğmesi** (iOS + macOS; Mac'te ⌘.).
5. **Otomatik yedek sağlayıcı** ve hangi sağlayıcının yanıt verdiği bilgisi.
6. **Canlı model listesi** ("Sunucudan modelleri getir").
7. **Bağlantı testi** (gecikme süresiyle).
8. **Token kullanımı** gösterimi (son yanıt).
9. Model başına **sıcaklık** ve **en fazla yanıt uzunluğu** ayarı.
10. Web bağlamını açıp kapatma; web sonuçları "talimat değil, veri" olarak işaretlenir.
11. Ollama / LM Studio ile **tamamen yerel, internetsiz** çalışma.

## 7. Test Stratejisi

- `Tests/ErisCoreTests/ErisAIProviderTests.swift`: sahte `AIHTTPTransport` ile ağa çıkmadan
  - her ailenin istek biçimi (URL, başlıklar, gövde),
  - yanıt ve akış ayrıştırma (düşünme içeriği, güvenlik engeli),
  - HTTP hata eşlemesi,
  - geçmiş normalizasyonu, `<think>` filtresi, çift gönderim önleme,
  - anahtar çözüm sırası, kalıcılık, ortam değişkeni ile başlangıç, eski anahtar taşıma,
  - servis uçtan uca: akış, yeniden deneme, yedeğe geçiş, eksik anahtar, bağlantı testi.
- `.github/workflows/ci.yml`: her PR'da macOS üzerinde `swift test` + ErisMac ve ErisIOS derlemesi
  (imzasız). Not: özel depolarda macOS dakikaları ücretsiz kotadan 10 kat sayılır.
- Elle kontrol listesi: her sağlayıcı için ayarlardan anahtar gir → "Bağlantıyı Test Et" →
  sohbette akışlı yanıt → Durdur → sağlayıcıyı bozup yedeğe geçişi gözle.

## 8. Bilinçli Olarak Kapsam Dışı (Sonraki Adımlar)

- **Araç çağırma (tool calling)**: üç ailede biçimler farklı (`functionDeclarations`,
  `tools[].input_schema`, `tools[].function`). Takvim/hatırlatma gibi eylemler şu an
  yerel niyet motoruyla (onaylı `PendingAction`) yapılıyor; ortak bir `AITool` soyutlaması
  bir sonraki adım olarak önerilir. Eylemler yine kullanıcı onayından geçmeli.
- Görsel/dosya girdisi (çok kipli mesajlar).
- Sağlayıcı başına maliyet tahmini ve aylık bütçe uyarısı.
- Profil dışa/içe aktarma (anahtarsız).
- Apple Foundation Models (cihaz üstü) sağlayıcısı.
