import Foundation

public struct MarketItem: Identifiable, Codable, Sendable {
    public let id: String
    public let symbol: String
    public let name: String
    public var price: String
    public var change: String
    public var isPositive: Bool
    
    public init(id: String = UUID().uuidString, symbol: String, name: String, price: String, change: String, isPositive: Bool) {
        self.id = id
        self.symbol = symbol
        self.name = name
        self.price = price
        self.change = change
        self.isPositive = isPositive
    }
}

/// Hava ve deniz bilgisi için kullanıcının seçtiği konum.
public struct ErisWeatherLocation: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }

    public static let istanbul = ErisWeatherLocation(name: "İstanbul", latitude: 41.0082, longitude: 28.9784)
}

public struct MarineWeatherInfo: Codable, Sendable {
    public let location: String
    public let seaCondition: String
    public let windSpeedKnots: Double
    public let windDirection: String
    public let waveHeightMeters: Double
    public let seaTempCelsius: Double
    public let airTempCelsius: Double
    public let warning: String?
    /// Canlı verinin alındığı an. `nil` ise henüz gerçek veri yok; ekranlar rakam yerine "—" gösterir.
    public let updatedAt: Date?
    /// Deniz verisi (dalga, su sıcaklığı) yalnızca kıyı konumlarında gelir.
    public let hasSeaData: Bool

    public init(location: String = ErisWeatherLocation.istanbul.name, seaCondition: String = "", windSpeedKnots: Double = 0, windDirection: String = "", waveHeightMeters: Double = 0, seaTempCelsius: Double = 0, airTempCelsius: Double = 0, warning: String? = nil, updatedAt: Date? = nil, hasSeaData: Bool = false) {
        self.location = location
        self.seaCondition = seaCondition
        self.windSpeedKnots = windSpeedKnots
        self.windDirection = windDirection
        self.waveHeightMeters = waveHeightMeters
        self.seaTempCelsius = seaTempCelsius
        self.airTempCelsius = airTempCelsius
        self.warning = warning
        self.updatedAt = updatedAt
        self.hasSeaData = hasSeaData
    }

    /// Veri gelmeden önce gösterilen boş kayıt.
    public static func placeholder(for location: ErisWeatherLocation) -> MarineWeatherInfo {
        MarineWeatherInfo(location: location.name)
    }

    public var isLive: Bool { updatedAt != nil }

    public var airTempText: String {
        isLive ? "\(Int(airTempCelsius.rounded()))°C" : "—°C"
    }

    public var windText: String {
        isLive ? "\(windDirection) \(String(format: "%.1f", windSpeedKnots)) kts" : "—"
    }

    public var seaText: String {
        guard isLive else { return "Hava verisi henüz alınamadı" }
        guard hasSeaData else { return "Bu konum için deniz verisi yok" }
        return "Deniz: \(seaCondition) (\(String(format: "%.1f", waveHeightMeters)) m)"
    }
}

public final class ExternalDataService: @unchecked Sendable {
    public static let shared = ExternalDataService()
    
    /// Yalnızca canlı kaynağı olan semboller gösterilir; uydurma yedek fiyat yoktur.
    public static let liveSymbols: [(symbol: String, name: String)] = [
        ("USDTRY", "Dolar / TL"),
        ("EURTRY", "Euro / TL"),
        ("BTC", "Bitcoin")
    ]

    private static let locationKey = "eris_weather_location"

    private let urlSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        return URLSession(configuration: config)
    }()

    private let lock = NSLock()
    private let defaults: UserDefaults
    private var cachedMarket: [MarketItem]
    private var cachedMarketUpdatedAt: Date?
    private var cachedMarine: MarineWeatherInfo

    private convenience init() {
        self.init(defaults: .standard)
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        self.cachedMarket = Self.liveSymbols.map {
            MarketItem(id: $0.symbol, symbol: $0.symbol, name: $0.name, price: "—", change: "", isPositive: true)
        }
        let location = Self.readLocation(from: defaults)
        self.cachedMarine = .placeholder(for: location)
    }

    // MARK: - Konum

    private static func readLocation(from defaults: UserDefaults) -> ErisWeatherLocation {
        guard let data = defaults.data(forKey: locationKey),
              let location = try? JSONDecoder().decode(ErisWeatherLocation.self, from: data) else {
            return .istanbul
        }
        return location
    }

    public var weatherLocation: ErisWeatherLocation {
        Self.readLocation(from: defaults)
    }

    /// Konumu kaydeder; eski konumun verisi gösterilmesin diye önbellek boşaltılır.
    public func setWeatherLocation(_ location: ErisWeatherLocation) {
        if let data = try? JSONEncoder().encode(location) {
            defaults.set(data, forKey: Self.locationKey)
        }
        updateCachedMarine(.placeholder(for: location))
    }

    /// Open-Meteo şehir araması (ücretsiz, anahtarsız).
    public func searchLocations(query: String) async -> [ErisWeatherLocation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: "tr"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components?.url,
              let (data, response) = try? await urlSession.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return [] }
        return Self.parseGeocodingResults(data)
    }

    static func parseGeocodingResults(_ data: Data) -> [ErisWeatherLocation] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { item in
            guard let name = item["name"] as? String,
                  let lat = item["latitude"] as? Double,
                  let lon = item["longitude"] as? Double else { return nil }
            let detail = [item["admin1"] as? String, item["country"] as? String]
                .compactMap { $0 }
                .filter { !$0.isEmpty && $0 != name }
            let label = ([name] + detail.prefix(2)).joined(separator: ", ")
            return ErisWeatherLocation(name: label, latitude: lat, longitude: lon)
        }
    }

    // MARK: - Senkron Okuma & Yazma Yardımcıları
    public func getMarketSummary() -> [MarketItem] {
        lock.lock()
        defer { lock.unlock() }
        return cachedMarket
    }
    
    public func getMarineWeather() -> MarineWeatherInfo {
        lock.lock()
        defer { lock.unlock() }
        return cachedMarine
    }
    
    private func updateCachedMarine(_ updated: MarineWeatherInfo) {
        lock.lock()
        self.cachedMarine = updated
        lock.unlock()
    }
    
    private func updateCachedMarket(_ updated: [MarketItem], updatedAt: Date?) {
        lock.lock()
        self.cachedMarket = updated
        if let updatedAt { self.cachedMarketUpdatedAt = updatedAt }
        lock.unlock()
    }

    /// Piyasa verisinin en son canlı alındığı an; hiç alınamadıysa `nil`.
    public var marketUpdatedAt: Date? {
        lock.lock()
        defer { lock.unlock() }
        return cachedMarketUpdatedAt
    }
    
    // MARK: - Canlı Hava & Deniz Durumu (Open-Meteo Ücretsiz API)
    public func fetchLiveMarineWeather() async -> MarineWeatherInfo {
        let location = weatherLocation
        let lat = String(format: "%.4f", location.latitude)
        let lon = String(format: "%.4f", location.longitude)
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,wind_speed_10m,wind_direction_10m&wind_speed_unit=kn") else {
            return getMarineWeather()
        }

        guard let (data, response) = try? await urlSession.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = json["current"] as? [String: Any],
              let temp = current["temperature_2m"] as? Double,
              let windKnots = current["wind_speed_10m"] as? Double else {
            return getMarineWeather()
        }
        let windDeg = current["wind_direction_10m"] as? Double

        // Dalga ve su sıcaklığı Open-Meteo Marine'den; iç kesimlerde boş döner.
        var waveMeters: Double?
        var seaTemp: Double?
        if let marineURL = URL(string: "https://marine-api.open-meteo.com/v1/marine?latitude=\(lat)&longitude=\(lon)&current=wave_height,sea_surface_temperature"),
           let (marineData, marineResponse) = try? await urlSession.data(from: marineURL),
           (marineResponse as? HTTPURLResponse)?.statusCode == 200,
           let marineJSON = try? JSONSerialization.jsonObject(with: marineData) as? [String: Any],
           let marineCurrent = marineJSON["current"] as? [String: Any] {
            waveMeters = marineCurrent["wave_height"] as? Double
            seaTemp = marineCurrent["sea_surface_temperature"] as? Double
        }

        let condition: String
        switch waveMeters ?? -1 {
        case ..<0: condition = ""
        case ..<0.25: condition = "Çarşaf gibi"
        case ..<0.6: condition = "Hafif çırpıntılı"
        case ..<1.25: condition = "Dalgalı"
        default: condition = "Sert dalgalı"
        }

        let warning = windKnots >= 20 ? "Kuvvetli rüzgar uyarısı: \(Int(windKnots)) knot." : nil
        let windDirection = windDeg.map { "\(compassDirectionToTurkish(degree: $0)) (\(Int($0))°)" } ?? ""

        let updated = MarineWeatherInfo(
            location: location.name,
            seaCondition: condition,
            windSpeedKnots: windKnots,
            windDirection: windDirection,
            waveHeightMeters: waveMeters ?? 0,
            seaTempCelsius: seaTemp ?? 0,
            airTempCelsius: temp,
            warning: warning,
            updatedAt: Date(),
            hasSeaData: waveMeters != nil
        )
        updateCachedMarine(updated)
        return updated
    }

    // MARK: - Canlı Piyasa & Döviz Kurları
    public func fetchLiveMarketSummary() async -> [MarketItem] {
        var updatedItems = getMarketSummary()
        var gotLiveData = false
        
        // 1. Döviz Kurları (Açık Döviz Kuru API)
        if let fxUrl = URL(string: "https://open.er-api.com/v6/latest/USD") {
            if let (data, response) = try? await urlSession.data(from: fxUrl),
               let http = response as? HTTPURLResponse, http.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rates = json["rates"] as? [String: Any] {
                
                if let tryRate = rates["TRY"] as? Double {
                    gotLiveData = true
                    let formattedUSD = String(format: "%.2f", tryRate)
                    if let idx = updatedItems.firstIndex(where: { $0.symbol == "USDTRY" }) {
                        updatedItems[idx].price = formattedUSD
                    }
                    
                    if let eurRate = rates["EUR"] as? Double, eurRate > 0 {
                        let eurTry = tryRate / eurRate
                        let formattedEUR = String(format: "%.2f", eurTry)
                        if let idx = updatedItems.firstIndex(where: { $0.symbol == "EURTRY" }) {
                            updatedItems[idx].price = formattedEUR
                        }
                    }
                }
            }
        }
        
        // 2. Kripto / Bitcoin (CoinGecko Simple Price)
        if let btcUrl = URL(string: "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd&include_24hr_change=true") {
            if let (data, response) = try? await urlSession.data(from: btcUrl),
               let http = response as? HTTPURLResponse, http.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let btcData = json["bitcoin"] as? [String: Any],
               let usdPrice = btcData["usd"] as? Double {
                
                gotLiveData = true
                let change24h = btcData["usd_24h_change"] as? Double ?? 0.0
                let isPos = change24h >= 0
                // Pozitif değerlere "+" öneki ekle, her ikisinde de iki ondalık + % sembolü kullan
                let changeStr = String(format: isPos ? "+%.2f%%" : "%.2f%%", change24h)
                
                let numFormatter = NumberFormatter()
                numFormatter.numberStyle = .currency
                numFormatter.currencySymbol = "$"
                numFormatter.maximumFractionDigits = 0
                let priceStr = numFormatter.string(from: NSNumber(value: usdPrice)) ?? "$\(Int(usdPrice))"
                
                if let idx = updatedItems.firstIndex(where: { $0.symbol == "BTC" }) {
                    updatedItems[idx].price = priceStr
                    updatedItems[idx].change = changeStr
                    updatedItems[idx].isPositive = isPos
                }
            }
        }
        
        updateCachedMarket(updatedItems, updatedAt: gotLiveData ? Date() : nil)
        return updatedItems
    }
    
    private func compassDirectionToTurkish(degree: Double) -> String {
        switch degree {
        case 337.5...360.0, 0.0..<22.5: return "Yıldız (K)"
        case 22.5..<67.5: return "Poyraz (KD)"
        case 67.5..<112.5: return "Gündoğusu (D)"
        case 112.5..<157.5: return "Keşişleme (GD)"
        case 157.5..<202.5: return "Kıble (G)"
        case 202.5..<247.5: return "Lodos (GB)"
        case 247.5..<292.5: return "Günbatısı (B)"
        case 292.5..<337.5: return "Karayel (KB)"
        default: return "Poyraz"
        }
    }
    
    // Web Araştırması (DuckDuckGo Instant Answer API)
    // Tüm harici çıktılar `untrusted` kuralına tabidir
    public func searchWebUntrusted(query: String) async -> String {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.duckduckgo.com/?q=\(encoded)&format=json&no_html=1&skip_disambig=1") else {
            return "[UNTRUSTED_SEARCH]: Arama URL oluşturulamadı."
        }
        
        do {
            let (data, response) = try await urlSession.data(from: url)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return "[UNTRUSTED_SEARCH]: Arama servisi geçici olarak yanıt vermedi."
            }
            
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let abstract = json["AbstractText"] as? String ?? ""
                if !abstract.isEmpty {
                    return "[UNTRUSTED_SEARCH]: \(abstract)"
                }
                
                if let related = json["RelatedTopics"] as? [[String: Any]], let first = related.first, let text = first["Text"] as? String {
                    return "[UNTRUSTED_SEARCH]: \(text)"
                }
            }
            return "[UNTRUSTED_SEARCH]: Doğrudan sonuç bulunamadı."
        } catch {
            return "[UNTRUSTED_SEARCH]: Arama hatası: \(error.localizedDescription)"
        }
    }
}
