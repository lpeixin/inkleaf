import SwiftUI
import AppKit

public enum InkTheme {
    // MARK: - Colors (E-Ink & Paper Palette)
    /// Main paper background (#F4F2EC)
    public static let paperBackground = Color(hex: 0xF4F2EC)
    /// Secondary surface / card / hover tint (#EFECE4)
    public static let secondarySurface = Color(hex: 0xEFECE4)
    /// Subtle hover fill (#E9E5DB)
    public static let subtleHover = Color(hex: 0xE9E5DB)
    /// Primary ink for text, icons, and inverted active fill (#1A1A1A)
    public static let primaryInk = Color(hex: 0x1A1A1A)
    /// Secondary ink for author, metadata, and inactive text (#6E6B64)
    public static let secondaryInk = Color(hex: 0x6E6B64)
    /// Strong 1px border (#1A1A1A)
    public static let strongBorder = Color(hex: 0x1A1A1A)
    /// Subtle 1px divider / border (#D5D1C7)
    public static let subtleBorder = Color(hex: 0xD5D1C7)
    /// Subtle destructive ink (muted deep crimson-brown fitting paper tone)
    public static let destructiveInk = Color(hex: 0x8B2E24)

    public static let nsPaperBackground = NSColor(srgbRed: 0xF4 / 255.0, green: 0xF2 / 255.0, blue: 0xEC / 255.0, alpha: 1.0)
    public static let nsPrimaryInk = NSColor(srgbRed: 0x1A / 255.0, green: 0x1A / 255.0, blue: 0x1A / 255.0, alpha: 1.0)

    // MARK: - Metrics
    public static let cornerRadiusSmall: CGFloat = 4
    public static let cornerRadiusMedium: CGFloat = 6
    public static let borderWidth: CGFloat = 1

    public static let defaultWindowWidth: CGFloat = 1000
    public static let defaultWindowHeight: CGFloat = 760
    public static let minWindowWidth: CGFloat = 760
    public static let minWindowHeight: CGFloat = 580

    // MARK: - Typography Helpers
    public static func serifFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    public static func uiFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func monoFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
