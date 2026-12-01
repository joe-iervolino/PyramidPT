import Foundation
import os

extension Logger {
    /// Logs under the app's own bundle ID, whatever it's set to.
    init(category: String) {
        self.init(subsystem: Bundle.main.bundleIdentifier ?? "PyramidTrainer", category: category)
    }
}
