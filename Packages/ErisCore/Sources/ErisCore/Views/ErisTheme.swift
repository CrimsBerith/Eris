import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public struct ErisTheme {
    // 2.1 Tasarım Şartnamesi Renk Paleti (koyu): Grafit #121316, Bronz #A39890, Soğuk bronz #C4B5A5, Soğuk beyaz #E5E5E7.
    // Açık görünümde aynı adlar sıcak kâğıt zemine ve koyu bronza döner; renkler sistem görünümünü izler.

    /// Açık ve koyu görünüm için ayrı değer veren renk. Değerler 0-255 RGB.
    public static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0 / 255, green: c.1 / 255, blue: c.2 / 255, alpha: 1)
        })
        #elseif canImport(AppKit)
        return Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0 / 255, green: c.1 / 255, blue: c.2 / 255, alpha: 1)
        })
        #else
        return Color(red: dark.0 / 255, green: dark.1 / 255, blue: dark.2 / 255)
        #endif
    }

    // Zeminler
    public static let graphite = adaptive(light: (245, 243, 240), dark: (18, 19, 22))         // #F5F3F0 / #121316
    public static let graphiteLight = adaptive(light: (255, 255, 255), dark: (27, 29, 34))    // #FFFFFF / #1B1D22
    public static let graphiteSurface = adaptive(light: (234, 230, 225), dark: (34, 36, 42))  // #EAE6E1 / #22242A

    // Vurgu
    public static let bronzeAccent = adaptive(light: (130, 114, 101), dark: (163, 152, 144))     // #827265 / #A39890
    public static let bronzeHighlight = adaptive(light: (112, 94, 78), dark: (196, 181, 165))    // #705E4E / #C4B5A5
    public static let bronzeLight = adaptive(light: (150, 128, 108), dark: (217, 199, 184))
    public static let bronzeGlow = bronzeAccent.opacity(0.35)

    // Metin
    public static let coldWhite = adaptive(light: (28, 28, 30), dark: (229, 229, 231))   // birincil metin
    public static let coldGray = adaptive(light: (98, 100, 108), dark: (140, 143, 153))  // ikincil metin

    /// Zemine göre ince katman rengi: koyuda beyaz, açıkta siyah. `ink.opacity(0.06)` gibi kullanılır.
    public static let ink = adaptive(light: (0, 0, 0), dark: (255, 255, 255))
    /// Bronz, yeşil veya amber dolgu üstündeki metin rengi.
    public static let onAccent = adaptive(light: (255, 255, 255), dark: (0, 0, 0))

    // Durum
    public static let listeningGreen = adaptive(light: (26, 140, 82), dark: (56, 217, 138))
    public static let thinkingAmber = adaptive(light: (168, 108, 20), dark: (242, 191, 89))
    
    // MARK: - Kategori Renkleri
    public static let categoryDocument = adaptive(light: (30, 120, 190), dark: (115, 191, 242))
    public static let categoryTechnical = adaptive(light: (25, 140, 85), dark: (115, 230, 166))
    public static let categoryFinance = adaptive(light: (160, 115, 10), dark: (242, 204, 89))
    public static let categoryDesign = adaptive(light: (120, 80, 190), dark: (191, 153, 242))
    public static let categoryProject = adaptive(light: (190, 85, 50), dark: (242, 153, 115))
    public static let categoryPerson = adaptive(light: (20, 135, 135), dark: (115, 217, 217))
    public static let categoryFabric = adaptive(light: (175, 110, 25), dark: (242, 191, 115))
    public static let categoryMaritime = adaptive(light: (30, 110, 165), dark: (102, 179, 230))
    public static let sourceVoice = categoryDesign
    
    // MARK: - Glassmorphism Arka Plan Gradient
    public static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [
                graphite,
                adaptive(light: (236, 232, 227), dark: (14, 15, 17))
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    // MARK: - Kart Yüzey Gradient
    public static var cardSurfaceGradient: LinearGradient {
        LinearGradient(
            colors: [
                ink.opacity(0.06),
                ink.opacity(0.02)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    // MARK: - Kullanıcı Mesaj Baloncuğu Gradient
    public static var userBubbleGradient: LinearGradient {
        LinearGradient(
            colors: [graphiteSurface, graphiteLight],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    // MARK: - Kategori Rengi Helper
    public static func categoryColor(for category: MemoryCategory) -> Color {
        switch category {
        case .document: return categoryDocument
        case .technical: return categoryTechnical
        case .finance: return categoryFinance
        case .designIdea: return categoryDesign
        case .project: return categoryProject
        case .person: return categoryPerson
        case .fabricCost: return categoryFabric
        case .maritime: return categoryMaritime
        case .preference, .instruction: return bronzeHighlight
        }
    }
    
    // MARK: - Kaynak İkon Helper
    public static func sourceIcon(for source: String) -> String {
        switch source.lowercased() {
        case "voice": return "waveform"
        case "chat": return "bubble.left.fill"
        default: return "square.and.pencil"
        }
    }
    
    // MARK: - Kaynak Metin Helper
    public static func sourceDisplayName(for source: String) -> String {
        switch source.lowercased() {
        case "voice": return "Sesli"
        case "chat": return "Sohbet"
        default: return "Manuel"
        }
    }
}

// Durum Mikro-Animasyon Görünümü
public struct ErisStatusBadgeView: View {
    public let isListening: Bool
    public let isThinking: Bool
    public let isSpeaking: Bool

    @State private var pulse: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isListening: Bool, isThinking: Bool, isSpeaking: Bool) {
        self.isListening = isListening
        self.isThinking = isThinking
        self.isSpeaking = isSpeaking
    }

    public var body: some View {
        HStack(spacing: 7) {
            ZStack {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)

                // Reduce Motion aktifse nabız halkasını gizle
                if (isListening || isThinking || isSpeaking) && !reduceMotion {
                    Circle()
                        .stroke(statusColor.opacity(0.6), lineWidth: 1.5)
                        .frame(width: pulse ? 18 : 8, height: pulse ? 18 : 8)
                        .opacity(pulse ? 0 : 0.8)
                }
            }
            .accessibilityHidden(true) // Dekoratif durum göstergesi

            Text(statusText)
                .font(.system(.caption2, design: .rounded).weight(.semibold))
                .foregroundColor(statusColor)
                .transition(.opacity)
                .accessibilityLabel(statusText) // VoiceOver için durum metni
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(statusColor.opacity(0.12))
                .overlay(
                    Capsule()
                        .stroke(statusColor.opacity(0.3), lineWidth: 0.8)
                )
        )
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
    
    private var statusColor: Color {
        if isListening {
            return ErisTheme.listeningGreen
        } else if isThinking {
            return ErisTheme.thinkingAmber
        } else if isSpeaking {
            return ErisTheme.bronzeHighlight
        } else {
            return ErisTheme.coldGray
        }
    }
    
    private var statusText: String {
        if isListening {
            return "Dinliyor…"
        } else if isThinking {
            return "Düşünüyor…"
        } else if isSpeaking {
            return "Konuşuyor…"
        } else {
            return "Hazır"
        }
    }
}

// MARK: - Hex Color Extension
public extension Color {
    init(hex: String) {
        let cleanHex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleanHex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleanHex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
