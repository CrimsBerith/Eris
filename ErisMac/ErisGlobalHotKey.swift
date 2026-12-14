import AppKit
import Carbon.HIToolbox

/// Ayarlar'dan seçilebilen global kısayollar.
enum ErisHotKeyPreset: String, CaseIterable, Identifiable {
    case commandShiftE
    case optionSpace
    case controlOptionE
    case off

    static let defaultsKey = "eris_global_hotkey"

    var id: String { rawValue }

    /// Menülerde ve ayarlarda gösterilen kısayol.
    var symbol: String {
        switch self {
        case .commandShiftE: return "⌘⇧E"
        case .optionSpace: return "⌥Space"
        case .controlOptionE: return "⌃⌥E"
        case .off: return "Kapalı"
        }
    }

    fileprivate var keyCode: UInt32? {
        switch self {
        case .commandShiftE, .controlOptionE: return UInt32(kVK_ANSI_E)
        case .optionSpace: return UInt32(kVK_Space)
        case .off: return nil
        }
    }

    fileprivate var modifiers: UInt32 {
        switch self {
        case .commandShiftE: return UInt32(cmdKey | shiftKey)
        case .optionSpace: return UInt32(optionKey)
        case .controlOptionE: return UInt32(controlKey | optionKey)
        case .off: return 0
        }
    }

    static var current: ErisHotKeyPreset {
        get {
            UserDefaults.standard.string(forKey: defaultsKey).flatMap(ErisHotKeyPreset.init(rawValue:)) ?? .commandShiftE
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
        }
    }
}

/// Uygulama arka plandayken de çalışan global kısayol.
/// `NSEvent.addGlobalMonitorForEvents` erişilebilirlik izni ister ve App Sandbox'ta çalışmaz;
/// Carbon `RegisterEventHotKey` izin istemeden yalnız bu tuş birleşimini dinler.
@MainActor
final class ErisGlobalHotKey {
    static let shared = ErisGlobalHotKey()

    /// Kısayola basıldığında çağrılır.
    var onPress: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    private init() {}

    /// Kayıtlı ön ayarı uygular; `.off` ise kısayolu kaldırır.
    func apply(_ preset: ErisHotKeyPreset) {
        unregister()
        guard let keyCode = preset.keyCode else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ in
                Task { @MainActor in
                    ErisGlobalHotKey.shared.onPress?()
                }
                return OSStatus(noErr)
            },
            1,
            &eventType,
            nil,
            &handlerRef
        )
        guard installStatus == OSStatus(noErr) else { return }

        let hotKeyID = EventHotKeyID(signature: OSType(0x4552_4953), id: 1) // "ERIS"
        let registerStatus = RegisterEventHotKey(
            keyCode,
            preset.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if registerStatus != OSStatus(noErr) {
            unregister()
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
    }
}
