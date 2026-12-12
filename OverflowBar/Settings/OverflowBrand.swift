import SwiftUI

/// Adaptive colors for OverflowBar's own artwork. Native controls retain the user's accent.
enum OverflowBrand {
    static let cobalt = color("Cobalt", light: 0x2453CF, dark: 0x8DAEFF)
    static let ink = color("Ink", light: 0x192234, dark: 0xEAF0FC)
    static let paper = color("Paper", light: 0xF6F8FD, dark: 0x171C26)

    private static func color(_ name: String, light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: NSColor.Name(name)) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}
