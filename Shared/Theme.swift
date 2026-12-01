import SwiftUI
import UIKit

/// Scoreboard / iron plates palette from the web prototype.
enum Theme {
    static let bg = Color(light: 0xF4F2EE, dark: 0x16181B)
    static let card = Color(light: 0xFFFFFF, dark: 0x202328)
    static let ink = Color(light: 0x17191C, dark: 0xF1EFE9)
    static let mute = Color(light: 0x62666D, dark: 0x9AA0A8)
    static let line = Color(light: 0xDCD8D0, dark: 0x33373D)
    static let red = Color(hex: 0xD7263D)
    static let blue = Color(light: 0x2B4C7E, dark: 0x6F9AD6)
    static let empty = Color(light: 0xE4E0D8, dark: 0x2C3036)

    /// Fixed colours for the lock screen, which is always drawn dark.
    static let graphite = Color(hex: 0x16181B)
    static let chalk = Color(hex: 0xF1EFE9)
    static let lightBlue = Color(hex: 0x6F9AD6)
    static let darkMute = Color(hex: 0x9AA0A8)

    /// Big condensed scoreboard numbers.
    static func number(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.condensed).monospacedDigit()
    }

    static func heading(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.condensed)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
