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
        /// The exercise split for that step, e.g. "2 pull-ups + 2 burpees".
        /// Nil when no exercise is named. Optional, so older states still decode.
        var detail: String? = nil
        /// Each exercise's reps for that step in a superset, e.g. [2, 2]. Nil for one exercise.
        var parts: [Int]? = nil
    }

    var totalSteps: Int
}

extension PyramidActivityAttributes.ContentState {
    init(_ state: WorkoutState) {
        switch state.phase {
        case .work:
            self.init(phase: .work, stepNumber: state.index + 1, reps: state.current?.reps ?? 0,
                      restStart: nil, restEnd: nil, totalReps: state.totalReps,
                      detail: state.current.flatMap { state.settings.describe(level: $0.level) },
                      parts: state.current.flatMap { Self.parts(state.settings, level: $0.level) })
        case .rest(let start, let end):
            self.init(phase: .rest, stepNumber: state.index + 1, reps: state.next?.reps ?? 0,
                      restStart: start, restEnd: end, totalReps: state.totalReps,
                      detail: state.next.flatMap { state.settings.describe(level: $0.level) },
                      parts: state.next.flatMap { Self.parts(state.settings, level: $0.level) })
        case .done:
            self.init(phase: .done, stepNumber: state.totalSteps, reps: 0,
                      restStart: nil, restEnd: nil, totalReps: state.totalReps)
        }
    }

    private static func parts(_ settings: PyramidSettings, level: Int) -> [Int]? {
        settings.exercises.count > 1 ? settings.breakdown(level: level).map(\.reps) : nil
    }

    /// The small island's number: "4", or "2+2" for a superset.
    var compactReps: String { parts.map { $0.map(String.init).joined(separator: "+") } ?? "\(reps)" }
}
