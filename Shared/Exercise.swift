import Foundation

/// An exercise a step can be made of. Saved with each workout and written into
/// the Garmin file, so Garmin Connect shows the exercise instead of "Unknown".
enum Exercise: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case pushUps, pullUps, chinUps, dips, squats, burpees, sitUps, lunges

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "Not set"
        case .pushUps: "Push-ups"
        case .pullUps: "Pull-ups"
        case .chinUps: "Chin-ups"
        case .dips: "Dips"
        case .squats: "Squats"
        case .burpees: "Burpees"
        case .sitUps: "Sit-ups"
        case .lunges: "Lunges"
        }
    }

    /// "1 pull-up", "4 burpees". Without an exercise: "1 rep", "4 reps".
    func count(_ n: Int) -> String {
        let one: String = switch self {
        case .none: "rep"
        case .pushUps: "push-up"
        case .pullUps: "pull-up"
        case .chinUps: "chin-up"
        case .dips: "dip"
        case .squats: "squat"
        case .burpees: "burpee"
        case .sitUps: "sit-up"
        case .lunges: "lunge"
        }
        return n == 1 ? "1 \(one)" : "\(n) \(one)s"
    }

    /// Garmin's exercise category and exercise number, from the FIT SDK profile
    /// (exercise_category and the matching *_exercise_name table). Nil leaves the
    /// set's exercise empty, which Garmin shows as "Unknown".
    var garminCode: (category: UInt16, name: UInt16)? {
        switch self {
        case .none: nil
        case .pushUps: (22, 77)     // push_up / push_up
        case .pullUps: (21, 38)     // pull_up / pull_up
        case .chinUps: (21, 39)     // pull_up / chin_up
        case .dips: (30, 2)         // triceps_extension / body_weight_dip
        case .squats: (28, 100)     // squat / air_squat
        case .burpees: (29, 0)      // total_body / burpee
        case .sitUps: (27, 37)      // sit_up / sit_up
        case .lunges: (17, 32)      // lunge / lunge
        }
    }
}

/// One exercise in a step, and how many reps of it each step level adds.
struct ExerciseEntry: Codable, Equatable, Hashable, Sendable {
    var exercise: Exercise = .none
    var repsPerStep: Int = 1
}
