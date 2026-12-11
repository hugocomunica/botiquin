import SwiftUI

/// Colors from the approved design (dark, "A + B").
enum Palette {
    static let background = Color(hex: 0x14171D)
    static let sidebar = Color(hex: 0x1A1E25)
    static let card = Color(hex: 0x1E222A)
    static let line = Color(hex: 0x2A2F39)
    static let track = Color(hex: 0x2F3541)
    static let selected = Color(hex: 0x2C313C)
    static let sub = Color(hex: 0x9BA0AD)
    static let text = Color(hex: 0xF2F3F7)
    static let accent = Color(hex: 0x0A6EDB)

    static let green = Color(hex: 0x30D158)
    static let orange = Color(hex: 0xFF9F0A)
    static let red = Color(hex: 0xFF453A)
    static let blue = Color(hex: 0x0A84FF)
    static let purple = Color(hex: 0xBF5AF2)
    static let cyan = Color(hex: 0x64D2FF)
    static let teal = Color(hex: 0x40C8E0)
    static let pink = Color(hex: 0xFF375F)
    static let indigo = Color(hex: 0x5E5CE6)
    static let gray = Color(hex: 0x8E929C)

    static func dot(_ s: Status) -> Color {
        switch s { case .ok: return green; case .warn: return orange; case .bad: return red; case .unknown: return gray }
    }
    static func pillBackground(_ s: Status) -> Color {
        switch s {
        case .ok: return Color(hex: 0x1F3A2A); case .warn: return Color(hex: 0x3A2E14)
        case .bad: return Color(hex: 0x3D1A18); case .unknown: return Color(hex: 0x2A2E36)
        }
    }
    static func pillText(_ s: Status) -> Color {
        switch s {
        case .ok: return Color(hex: 0x6EE095); case .warn: return Color(hex: 0xFFC069)
        case .bad: return Color(hex: 0xFF8A80); case .unknown: return Color(hex: 0xC2C6CF)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
