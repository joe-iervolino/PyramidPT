import Foundation

// The pyramid rules. Pure value types, no UI, no timers: everything is
// worked out from dates passed in, so it can be unit tested and stays
// correct after the phone has been locked.

enum Progression: String, Codable, CaseIterable, Identifiable, Sendable {
    case up, down, both

    var id: String { rawValue }

    /// Label for the setup picker.
    var label: String {
        switch self {
        case .up: "Up only"
        case .down: "Down only"
        case .both: "Up & down"
        }
    }

    /// Used in workout names, e.g. "Up & down pyramid · 5 steps".
    var shortName: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .both: "Up & down"
        }
    }
}

struct PyramidSettings: Codable, Equatable, Sendable {
    static let restRange = 1...600
    static let stepsRange = 1...20
    static let repsRange = 1...50
    /// Most exercises in one step (a superset).
    static let maxExercises = 4

    /// Base rest unit in seconds. Rest after a step = step level × this.
    var restPerStep: Int = 10
    /// Height of the pyramid.
    var steps: Int = 3
    /// What each step is made of, in order. Each exercise's reps for a step =
    /// level × its reps per step. Reps don't affect rest.
    var exercises: [ExerciseEntry] = [ExerciseEntry()]
    var progression: Progression = .both

    init(restPerStep: Int = 10, steps: Int = 3, repsPerStep: Int = 1, progression: Progression = .both) {
        self.init(restPerStep: restPerStep, steps: steps,
                  exercises: [ExerciseEntry(repsPerStep: repsPerStep)], progression: progression)
    }

    init(restPerStep: Int, steps: Int, exercises: [ExerciseEntry], progression: Progression) {
        self.restPerStep = restPerStep
        self.steps = steps
        self.exercises = exercises
        self.progression = progression
    }

    /// Reps a step level adds, all exercises together.
    var repsPerStep: Int { exercises.reduce(0) { $0 + $1.repsPerStep } }

    /// `restPerStep` is still stored under its original name, "restPerSet", and
    /// settings from before exercises existed only have "repsPerStep".
    private enum CodingKeys: String, CodingKey {
        case restPerStep = "restPerSet"
        case steps, repsPerStep, progression, exercises
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        restPerStep = try c.decode(Int.self, forKey: .restPerStep)
        steps = try c.decode(Int.self, forKey: .steps)
        progression = try c.decode(Progression.self, forKey: .progression)
        if let list = try c.decodeIfPresent([ExerciseEntry].self, forKey: .exercises) {
            exercises = list
        } else {
            exercises = [ExerciseEntry(repsPerStep: try c.decodeIfPresent(Int.self, forKey: .repsPerStep) ?? 1)]
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(restPerStep, forKey: .restPerStep)
        try c.encode(steps, forKey: .steps)
        try c.encode(progression, forKey: .progression)
        try c.encode(exercises, forKey: .exercises)
        try c.encode(repsPerStep, forKey: .repsPerStep)
    }

    func clamped() -> PyramidSettings {
        var s = self
        s.restPerStep = min(max(restPerStep, Self.restRange.lowerBound), Self.restRange.upperBound)
        s.steps = min(max(steps, Self.stepsRange.lowerBound), Self.stepsRange.upperBound)
        s.exercises = Array(exercises.prefix(Self.maxExercises)).map {
            ExerciseEntry(exercise: $0.exercise,
                          repsPerStep: min(max($0.repsPerStep, Self.repsRange.lowerBound), Self.repsRange.upperBound))
        }
        if s.exercises.isEmpty { s.exercises = [ExerciseEntry()] }
        return s
    }

    /// True if the only difference is which exercises are named: same steps, reps
    /// and rest, so a pyramid in progress can carry on.
    func sameWorkout(as other: PyramidSettings) -> Bool {
        restPerStep == other.restPerStep && steps == other.steps && progression == other.progression
            && exercises.map(\.repsPerStep) == other.exercises.map(\.repsPerStep)
    }

    /// Each exercise's reps for a step at `level`.
    func breakdown(level: Int) -> [(exercise: Exercise, reps: Int)] {
        exercises.map { ($0.exercise, level * $0.repsPerStep) }
    }

    /// "2 pull-ups + 4 burpees", "3 push-ups". Nil when no exercise is named.
    func describe(level: Int) -> String? {
        guard exercises.count > 1 || exercises.first?.exercise != Exercise.none else { return nil }
        return breakdown(level: level).map { $0.exercise.count($0.reps) }.joined(separator: " + ")
    }

    var planName: String { "\(progression.shortName) pyramid · \(steps) \(steps == 1 ? "step" : "steps")" }
}

struct PyramidStep: Equatable, Sendable {
    let level: Int
    let reps: Int
    /// Seconds of rest after this step. 0 for the final step: the pyramid ends right away.
    let rest: Int
}

enum PyramidPlan {
    /// Up: 1…N. Down: N…1. Up & down: 1…N…1 with the peak once.
    static func levels(steps: Int, progression: Progression) -> [Int] {
        guard steps >= 1 else { return [] }
        let up = Array(1...steps)
        switch progression {
        case .up: return up
        case .down: return up.reversed()
        case .both: return up + up.dropLast().reversed()
        }
    }

    static func steps(for settings: PyramidSettings) -> [PyramidStep] {
        let levels = levels(steps: settings.steps, progression: settings.progression)
        return levels.enumerated().map { i, level in
            let isLast = i == levels.count - 1
            return PyramidStep(
                level: level,
                reps: level * settings.repsPerStep,
                rest: isLast ? 0 : level * settings.restPerStep
            )
        }
    }
}

extension PyramidPlan {
    struct Totals: Equatable, Sendable {
        let steps: Int
        let reps: Int
        let restSeconds: Int
    }

    static func totals(for settings: PyramidSettings) -> Totals {
        let plan = steps(for: settings)
        return Totals(
            steps: plan.count,
            reps: plan.reduce(0) { $0 + $1.reps },
            restSeconds: plan.reduce(0) { $0 + $1.rest }
        )
    }

    /// Rough guess at how long one rep takes, for the time estimate only.
    static let estimatedSecondsPerRep = 3

    /// Whole workout in minutes, rounded: all the rest plus a few seconds per rep. At least 1.
    static func estimatedMinutes(for settings: PyramidSettings) -> Int {
        let t = totals(for: settings)
        let seconds = Double(t.restSeconds + t.reps * estimatedSecondsPerRep)
        return max(1, Int((seconds / 60).rounded()))
    }
}

struct LoggedStep: Codable, Equatable, Sendable, Identifiable {
    var number: Int
    var reps: Int
    /// When Complete step was tapped.
    var at: Date
    /// When the rest after this step ended (ran out or was skipped). Nil while
    /// resting, after the last step, and in workouts saved by earlier versions.
    var restEndedAt: Date?
    var id: Int { number }
}

enum WorkoutPhase: Codable, Equatable, Sendable {
    /// Waiting for the user to do the reps and tap Complete step.
    case work
    /// Resting. The countdown is always worked out from `end`, never by counting ticks.
    case rest(start: Date, end: Date)
    case done
}

struct WorkoutState: Codable, Equatable, Sendable {
    var settings: PyramidSettings
    /// Index into `plan` of the current step (or the step just finished, while resting).
    var index: Int = 0
    var phase: WorkoutPhase = .work
    /// Oldest first.
    var log: [LoggedStep] = []
    /// Time of the first Complete step tap.
    var startedAt: Date?
    /// Time the last step was completed.
    var finishedAt: Date?

    init(settings: PyramidSettings) {
        self.settings = settings.clamped()
    }

    var plan: [PyramidStep] { PyramidPlan.steps(for: settings) }
    var totalSteps: Int { plan.count }
    var current: PyramidStep? { plan.indices.contains(index) ? plan[index] : nil }
    var next: PyramidStep? { plan.indices.contains(index + 1) ? plan[index + 1] : nil }
    var totalReps: Int { log.reduce(0) { $0 + $1.reps } }
    var hasStarted: Bool { !log.isEmpty }
    var isDone: Bool { phase == .done }
    var isResting: Bool { if case .rest = phase { true } else { false } }
    /// Started and not finished: the app should keep running in the background.
    var isInProgress: Bool { hasStarted && !isDone }

    var restEnd: Date? { if case .rest(_, let end) = phase { end } else { nil } }

    /// Seconds of rest left, never negative. 0 when not resting.
    func remaining(at now: Date) -> TimeInterval {
        guard let end = restEnd else { return 0 }
        return max(0, end.timeIntervalSince(now))
    }

    /// 0 at the start of rest, 1 at the end.
    func restProgress(at now: Date) -> Double {
        guard case .rest(let start, let end) = phase else { return isDone ? 1 : 0 }
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(start) / total))
    }

    /// Logs the current step and starts its rest (or finishes the pyramid after the last step).
    @discardableResult
    mutating func completeStep(at now: Date) -> Bool {
        guard phase == .work, let step = current else { return false }
        if startedAt == nil { startedAt = now }
        log.append(LoggedStep(number: index + 1, reps: step.reps, at: now))
        if step.rest > 0 {
            phase = .rest(start: now, end: now.addingTimeInterval(TimeInterval(step.rest)))
        } else {
            moveToNextStep(at: now)
        }
        return true
    }

    @discardableResult
    mutating func skipRest(at now: Date) -> Bool {
        guard isResting else { return false }
        moveToNextStep(at: now)
        return true
    }

    /// Moves on if the rest has run out. Only ever moves one step: the next
    /// step still waits for the user, however long the phone was locked.
    @discardableResult
    mutating func advance(to now: Date) -> Bool {
        guard let end = restEnd, now >= end else { return false }
        moveToNextStep(at: end)
        return true
    }

    private mutating func moveToNextStep(at date: Date) {
        if isResting, !log.isEmpty {
            log[log.count - 1].restEndedAt = date
        }
        index += 1
        if index >= plan.count {
            index = plan.count
            phase = .done
            finishedAt = date
        } else {
            phase = .work
        }
    }

    /// Seconds from the first tap to the end of the workout (or to `now` if unfinished).
    func durationSeconds(at now: Date) -> Int {
        guard let startedAt else { return 0 }
        let end = finishedAt ?? now
        return max(0, Int(end.timeIntervalSince(startedAt).rounded()))
    }
}

/// When the 3-2-1 clip should play.
enum Countdown {
    static let clipLength: TimeInterval = 3

    /// When the clip should start for a rest ending at `end`.
    static func startTime(forRestEnding end: Date) -> Date {
        end.addingTimeInterval(-clipLength)
    }

    /// Where in the clip to start, given the rest time left. Starts partway in when
    /// less than 3 seconds remain. Nil when the rest is already over.
    static func clipOffset(remaining: TimeInterval) -> TimeInterval? {
        guard remaining > 0 else { return nil }
        return max(0, clipLength - remaining)
    }
}

enum Format {
    /// Countdown display: rounds up, "45" under a minute, "1:05" above.
    static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        return s >= 60 ? "\(s / 60):" + String(format: "%02d", s % 60) : "\(s)"
    }

    /// Workout length: "45s" or "8m 28s".
    static func duration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let m = s / 60
        return m > 0 ? "\(m)m " + String(format: "%02d", s % 60) + "s" : "\(s)s"
    }

    static func reps(_ n: Int) -> String { n == 1 ? "1 rep" : "\(n) reps" }

    /// Always minutes and seconds: "0:45", "16:30".
    static func minutesSeconds(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}
