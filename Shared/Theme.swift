import SwiftUI
import UIKit

/// iOS system colours, so the app sits with Settings and Fitness, plus two accents:
/// red while you lift, blue while you rest.
enum Theme {
    static let bg = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let ink = Color(uiColor: .label)
    static let mute = Color(uiColor: .secondaryLabel)
    static let line = Color(uiColor: .separator)
    static let red = Color(light: 0xD92D3F, dark: 0xFF4B57)
    static let blue = Color(light: 0x1F6FEB, dark: 0x5E9BFF)
    static let empty = Color(uiColor: .tertiarySystemFill)

    /// Fixed colours for the lock screen, which is always drawn dark.
    static let graphite = Color(hex: 0x16181B)
    static let chalk = Color(hex: 0xF1EFE9)
    static let lightBlue = Color(hex: 0x5E9BFF)
    static let darkMute = Color(hex: 0x9AA0A8)

    /// Big condensed scoreboard numbers.
    static func number(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.condensed).monospacedDigit()
    }

    /// Condensed headings, used only on the lock screen now.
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
