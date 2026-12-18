import SwiftUI
import AppKit

/// Colors from the approved design ("A + B"). Each one has a dark and a light value and follows the Mac's
/// appearance (System Settings › Appearance).
enum Palette {
    static let background = Color(dark: 0x14171D, light: 0xF2F3F7)
    static let sidebar = Color(dark: 0x1A1E25, light: 0xE8EAEF)
    static let card = Color(dark: 0x1E222A, light: 0xFFFFFF)
    static let line = Color(dark: 0x2A2F39, light: 0xE3E5EA)
    static let track = Color(dark: 0x2F3541, light: 0xE2E4EA)
    static let selected = Color(dark: 0x2C313C, light: 0xE4E7ED)
    static let sub = Color(dark: 0x9BA0AD, light: 0x6B7080)
    static let text = Color(dark: 0xF2F3F7, light: 0x1C1E24)
    static let body = Color(dark: 0xC7CAD3, light: 0x44474F)        // explanations under a title
    static let divider = Color(dark: 0x262B34, light: 0xD9DCE2)     // between sidebar and page
    static let sidebarText = Color(dark: 0xC7C9D1, light: 0x3A3D45)
    static let sidebarCurrent = Color(dark: 0xFFFFFF, light: 0x111318)
    static let sidebarSelected = Color(dark: 0x2C313C, light: 0xD8DCE4)
    static let macTile = Color(dark: 0x3A404C, light: 0x8E929C)
    static let macCard = Color(dark: 0x20252E, light: 0xFFFFFF)
    static let footnote = Color(dark: 0x7D828E, light: 0x8A8F99)
    static let danger = Color(dark: 0xC7342B, light: 0xD63A2F)       // red buttons for important things
    static let accent = Color(dark: 0x0A6EDB, light: 0x0A6EDB)

    static let green = Color(dark: 0x30D158, light: 0x34C759)
    static let orange = Color(dark: 0xFF9F0A, light: 0xFF9500)
    static let red = Color(dark: 0xFF453A, light: 0xFF3B30)
    static let blue = Color(dark: 0x0A84FF, light: 0x007AFF)
    static let purple = Color(dark: 0xBF5AF2, light: 0xAF52DE)
    static let cyan = Color(dark: 0x64D2FF, light: 0x32ADE6)
    static let teal = Color(dark: 0x40C8E0, light: 0x30B0C7)
    static let pink = Color(dark: 0xFF375F, light: 0xFF2D55)
    static let indigo = Color(dark: 0x5E5CE6, light: 0x5856D6)
    static let gray = Color(dark: 0x8E929C, light: 0x8E8E93)

    static func dot(_ s: Status) -> Color {
        switch s { case .ok: return green; case .warn: return orange; case .bad: return red; case .unknown: return gray }
    }
    static func pillBackground(_ s: Status) -> Color {
        switch s {
        case .ok: return Color(dark: 0x1F3A2A, light: 0xE1F5E6)
        case .warn: return Color(dark: 0x3A2E14, light: 0xFFF0D9)
        case .bad: return Color(dark: 0x3D1A18, light: 0xFDE3E1)
        case .unknown: return Color(dark: 0x2A2E36, light: 0xECEDF1)
        }
    }
    static func pillText(_ s: Status) -> Color {
        switch s {
        case .ok: return Color(dark: 0x6EE095, light: 0x1E7B3A)
        case .warn: return Color(dark: 0xFFC069, light: 0x9A5300)
        case .bad: return Color(dark: 0xFF8A80, light: 0xC0261D)
        case .unknown: return Color(dark: 0xC2C6CF, light: 0x5B606B)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    /// A color that changes with the Mac's appearance.
    init(dark: UInt32, light: UInt32) {
        func ns(_ h: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255,
                    blue: CGFloat(h & 0xFF) / 255, alpha: 1)
        }
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? ns(dark) : ns(light)
        })
    }
}
