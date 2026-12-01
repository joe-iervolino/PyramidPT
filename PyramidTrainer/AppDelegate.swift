import ActivityKit
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Called when the app is swiped away while it's running (it is, during a workout).
    /// iOS would otherwise leave the Live Activity on the lock screen and the workout
    /// indicator in the Dynamic Island with nothing behind them. The pyramid itself
    /// is kept, so reopening the app picks up where you were.
    func applicationWillTerminate(_ application: UIApplication) {
        MainActor.assumeIsolated { WorkoutController.shared.appWillTerminate() }
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            for activity in Activity<PyramidActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            done.signal()
        }
        // iOS gives the app a few seconds here; ending activities takes far less.
        _ = done.wait(timeout: .now() + 2)
    }
}
