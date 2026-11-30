import SwiftUI

enum AccessibilityPalette {
    static let authBackground: UInt32 = 0x09090A
    static let authSurface: UInt32 = 0x121212
    static let authMutedText: UInt32 = 0x919191
    static let authAccent: UInt32 = 0xD4FF5C
    static let feedBackground: UInt32 = 0x0D0D0D
    static let feedCard: UInt32 = 0x18181A
    static let feedSecondaryText: UInt32 = 0x9E9EA4
    static let profileBackground: UInt32 = 0x0D0D0D
    static let profileSurface: UInt32 = 0x1C1C1E
    static let profileSecondaryText: UInt32 = 0x8E8E93
    static let profileAccent: UInt32 = 0xB8E636
    static let feedAccent: UInt32 = 0xD4FF00
    static let tabBarBackground: UInt32 = 0x090909
    static let inactiveTabIcon: UInt32 = 0x7C7C80
    static let requestBadgeBackground: UInt32 = 0xC62828
    static let destructiveText: UInt32 = 0xFF6B6B
    static let primaryText: UInt32 = 0xF5F5F5
    static let buttonTextOnAccent: UInt32 = 0x000000

    static func color(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum AccessibilityAudit {
    static let minimumHitTarget = 44.0
    static let minimumTextContrast = 4.5
    static let minimumNonTextContrast = 3.0

    static func contrastRatio(foreground: UInt32, background: UInt32) -> Double {
        let foregroundLuminance = relativeLuminance(foreground)
        let backgroundLuminance = relativeLuminance(background)
        let lighter = max(foregroundLuminance, backgroundLuminance)
        let darker = min(foregroundLuminance, backgroundLuminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func relativeLuminance(_ color: UInt32) -> Double {
        func linearized(_ channel: UInt32) -> Double {
            let value = Double(channel) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }

        let red = linearized((color >> 16) & 0xFF)
        let green = linearized((color >> 8) & 0xFF)
        let blue = linearized(color & 0xFF)
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue
    }
}

extension View {
    /// Gives compact controls a VoiceOver-friendly minimum hit region without changing their artwork.
    func accessibleHitTarget() -> some View {
        frame(
            minWidth: AccessibilityAudit.minimumHitTarget,
            minHeight: AccessibilityAudit.minimumHitTarget
        )
        .contentShape(Rectangle())
    }
}
