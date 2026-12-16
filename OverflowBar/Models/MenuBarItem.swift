import AppKit
import ApplicationServices
import Combine

enum MenuBarSystemItemClassifier {
    static func isGenericControlCenterItem(_ title: String, owner: String? = nil) -> Bool {
        let normalized = normalize(title)
        let normalizedOwner = normalize(owner ?? "")
        return normalizedOwner.contains("controlcenter") &&
            ["item-0", "item0", "statusmenu", "menubaritem"].contains(normalized)
    }

    static func isProtected(_ title: String, owner: String? = nil) -> Bool {
        let normalized = normalize(title)
        let normalizedOwner = normalize(owner ?? "")
        // macOS 26 publishes Live Activities and the composite right-side
        // Control Center host as Item-11/Item-15. They are single,
        // non-draggable windows rather than individual status items; treating
        // either as managed makes every layout pass retry a drag that cannot
        // succeed.
        if normalizedOwner.contains("controlcenter"),
           ["item-11", "item-15"].contains(normalized) { return true }
        return normalized.contains("clock") ||
            normalized.contains("battery") ||
            normalized.contains("siri") ||
            normalized.contains("wifi") ||
            normalized.contains("bluetooth") ||
            normalized.contains("screenrecording") ||
            normalized.contains("bentobox") ||
            normalized.contains("audiovideomodule") ||
            normalized.contains("audioandvideocontrols")
    }

    static func canonicalName(_ title: String, owner: String? = nil) -> String {
        let normalized = normalize(title)
        if normalized.contains("wifi") { return "WiFi" }
        if normalized.contains("bluetooth") { return "Bluetooth" }
        if normalized.contains("battery") { return "Battery" }
        if normalized.contains("siri") { return "Siri" }
        if normalized.contains("screenrecording") { return "Screen Recording" }
        if normalized.contains("clock") { return "Clock" }
        if normalized.contains("controlcenter") { return "Control Center" }
        if normalized.contains("audioandvideocontrols") || normalized.contains("audiovideomodule") {
            return "Audio and Video Controls"
        }
        // While capture is active, Control Center exposes the privacy/media
        // indicators as BentoBox/AudioVideoModule windows. They are OS-owned
        // security indicators rather than draggable status items.
        if normalized.contains("bentobox") { return "Screen Recording" }
        if isProtected(title, owner: owner) && normalize(owner ?? "").contains("controlcenter") {
            return "Control Center Item"
        }
        return title
    }

    private static func normalize(_ title: String) -> String {
        title
            .replacingOccurrences(of: "‑", with: "-")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: " ", with: "")
            .lowercased()
    }
}

/// Accessibility-backed description of one right-side menu bar control.
final class MenuBarItem: ObservableObject, Identifiable {
    let id: String
    var title: String
    var ownerName: String
    var bundleIdentifier: String?
    let frame: CGRect
    var nativeRecord: EngineItemRecord?
    var axElement: AXUIElement?
    var supportsPressAction: Bool
    let windowID: CGWindowID?
    let ownerPID: pid_t?
    var isProtectedSystemItem: Bool
    @Published var iconImage: NSImage?
    let applicationIcon: NSImage?

    init(id: String, title: String, ownerName: String, bundleIdentifier: String?, frame: CGRect, axElement: AXUIElement?, iconImage: NSImage? = nil, applicationIcon: NSImage? = nil, supportsPressAction: Bool, windowID: CGWindowID? = nil, ownerPID: pid_t? = nil, isProtectedSystemItem: Bool = false) {
        self.id = id
        self.title = title
        self.ownerName = ownerName
        self.bundleIdentifier = bundleIdentifier
        self.frame = frame
        self.axElement = axElement
        self.iconImage = iconImage
        self.applicationIcon = applicationIcon
        self.supportsPressAction = supportsPressAction
        self.windowID = windowID
        self.ownerPID = ownerPID
        self.isProtectedSystemItem = isProtectedSystemItem
    }

    var tooltip: String {
        if title.isEmpty || title.localizedCaseInsensitiveCompare(ownerName) == .orderedSame { return ownerName }
        return "\(ownerName) — \(title)"
    }
    /// Control Center-hosted status windows contain monochrome template glyphs.
    /// Recolor those captures so white menu-bar glyphs remain visible on a
    /// light OverflowBar panel/settings surface; application-owned images keep
    /// their original colors.
    var usesTemplateIcon: Bool {
        iconImage != nil && (iconImage?.isTemplate == true || ownerName == "Control Center" || isProtectedSystemItem)
    }
    var isAlwaysVisibleSystemItem: Bool {
        guard isProtectedSystemItem else { return false }
        return title == "Screen Recording" ||
            title == "Audio and Video Controls" ||
            (title == "Control Center Item" && frame.width > 100)
    }
    var displayImage: NSImage? { iconImage ?? applicationIcon }
    /// The activation path used by the item. WindowServer-backed items do not
    /// expose an Accessibility press action, but they can still be activated
    /// using native mouse events after resolving their source application.
    var activationStatusSymbolName: String {
        if supportsPressAction { return "hand.tap" }
        if windowID != nil { return "bolt.fill" }
        return "exclamationmark.triangle"
    }
    var activationStatusHelp: String {
        if supportsPressAction { return "Supports Accessibility press" }
        if windowID != nil { return "Uses fast WindowServer activation" }
        return "Accessibility activation unavailable"
    }
    var hasUsableDisplayIcon: Bool {
        displayImage != nil || NSImage(systemSymbolName: fallbackSymbolName, accessibilityDescription: nil) != nil
    }

    var fallbackSymbolName: String {
        let value = title.lowercased().filter(\.isLetter)
        if value.contains("screenrecording") { return "record.circle" }
        if value.contains("controlcenter") { return "switch.2" }
        if value.contains("bluetooth") { return "antenna.radiowaves.left.and.right" }
        if value == "siri" { return "waveform.circle" }
        if value.contains("audio") || value.contains("sound") { return "speaker.wave.2.fill" }
        if value.contains("battery") { return "battery.75percent" }
        if value.contains("wifi") { return "wifi" }
        if value.contains("vpn") { return "lock.shield.fill" }
        if value.contains("clock") { return "clock.fill" }
        if value.contains("amphetamine") { return "bolt.fill" }
        return "circle.grid.2x2.fill"
    }
}
