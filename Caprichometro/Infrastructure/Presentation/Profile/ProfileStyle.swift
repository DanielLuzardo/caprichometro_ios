import SwiftUI

// Colores y medidas del perfil de Android, compartidos solo por las vistas de perfil.
enum ProfileStyle {
    static let background = AccessibilityPalette.color(AccessibilityPalette.profileBackground)
    static let sheet = color(0x161616)
    static let surface = AccessibilityPalette.color(AccessibilityPalette.profileSurface)
    static let lime = AccessibilityPalette.color(AccessibilityPalette.profileAccent)
    static let secondary = AccessibilityPalette.color(AccessibilityPalette.profileSecondaryText)
    static let destructive = AccessibilityPalette.color(AccessibilityPalette.destructiveText)
    static let divider = color(0x232325)

    static func color(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    static func avatarColor(for username: String) -> Color {
        let palette: [UInt32] = [0xA8B8F0, 0xF4A9B8, 0x82C8A9, 0xF6D086, 0xC5A8F0]
        let index = Int(abs(Int64(androidHash(username.lowercased()))) % Int64(palette.count))
        return color(palette[index])
    }

    static func memoryColors(for caprice: Caprice) -> [Color] {
        let palettes: [[UInt32]] = [
            [0x8C7A6B, 0x4A3F37],
            [0x5D7599, 0xD99B66, 0x3D4E5E],
            [0x8C3B2B, 0xD97925],
            [0x4A154B, 0x8E2DE2, 0x1A0933],
            [0x634832, 0x9C7A5B],
            [0x3B4D6B, 0x1E293B]
        ]
        let hash = androidHash(caprice.question) &+ androidHash(caprice.id)
        let index = Int(abs(Int64(hash)) % Int64(palettes.count))
        return palettes[index].map { color($0) }
    }

    // String.hashValue cambia entre ejecuciones. Android usa este hash UTF-16 estable.
    private static func androidHash(_ value: String) -> Int32 {
        Int32(bitPattern: value.utf16.reduce(UInt32(0)) { ($0 &* 31) &+ UInt32($1) })
    }
}
