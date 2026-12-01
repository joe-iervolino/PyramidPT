import ActivityKit
import Foundation
import os

/// Keeps the lock screen / Dynamic Island Live Activity in step with the workout.
@MainActor
final class LiveActivityManager {
    private let log = Logger(category: "liveactivity")
    private var activity: Activity<PyramidActivityAttributes>?

    func sync(_ state: WorkoutState) {
        guard state.hasStarted else {
            endAll()
            return
        }
        let content = ActivityContent(
            state: PyramidActivityAttributes.ContentState(state),
            staleDate: state.restEnd
        )
        if activity == nil {
            // Pick up the activity left by a previous launch of the app.
            activity = Activity<PyramidActivityAttributes>.activities.first {
                $0.activityState == .active || $0.activityState == .stale
            }
        }

        if state.isDone {
            if let activity {
                Task { await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(15 * 60))) }
            }
            activity = nil
            return
        }

        if let activity {
            Task { await activity.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            do {
                activity = try Activity.request(
                    attributes: PyramidActivityAttributes(totalSteps: state.totalSteps),
                    content: content,
                    pushType: nil
                )
            } catch {
                log.error("Live Activity failed to start: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func endAll() {
        activity = nil
        for a in Activity<PyramidActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
