import UIKit

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func restOver() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
