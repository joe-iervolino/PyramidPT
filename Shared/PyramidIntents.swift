import AppIntents
import Foundation

// Buttons on the Live Activity. These are compiled into both the app and the
// widget extension, but iOS always runs a LiveActivityIntent inside the app,
// so the work only happens there (and works without unlocking the phone).

struct CompleteStepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Complete step"
    static let description = IntentDescription("Logs the current pyramid step and starts the rest.")
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await WorkoutController.shared.completeStep()
        #endif
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let description = IntentDescription("Ends the current rest and moves to the next step.")
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await WorkoutController.shared.skipRest()
        #endif
        return .result()
    }
}
