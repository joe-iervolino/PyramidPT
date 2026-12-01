import ActivityKit
import Foundation

/// What the lock screen / Dynamic Island shows. The countdown is drawn by
/// iOS from `restEnd`, so the app doesn't need to update it every second.
struct PyramidActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable, Hashable { case work, rest, done }

        var phase: Phase
        /// Work: the step to do now. Rest: the step just finished.
        var stepNumber: Int
        /// Work: reps for this step. Rest: reps for the next step.
        var reps: Int
        var restStart: Date?
        var restEnd: Date?
        var totalReps: Int
    }

    var totalSteps: Int
}

extension PyramidActivityAttributes.ContentState {
    init(_ state: WorkoutState) {
        switch state.phase {
        case .work:
            self.init(phase: .work, stepNumber: state.index + 1, reps: state.current?.reps ?? 0,
                      restStart: nil, restEnd: nil, totalReps: state.totalReps)
        case .rest(let start, let end):
            self.init(phase: .rest, stepNumber: state.index + 1, reps: state.next?.reps ?? 0,
                      restStart: start, restEnd: end, totalReps: state.totalReps)
        case .done:
            self.init(phase: .done, stepNumber: state.totalSteps, reps: 0,
                      restStart: nil, restEnd: nil, totalReps: state.totalReps)
        }
    }
}
