import Foundation
import SwiftData
import os

/// A saved workout. Fields follow the web prototype's record. Every property has a
/// default and nothing is marked unique, so iCloud sync can be switched on later.
@Model
final class WorkoutRecord {
    var recordID: String = ""
    /// When the workout was saved.
    var date: Date = Date()
    var name: String = ""
    var mode: String = Progression.both.rawValue
    var steps: Int = 0
    var repsPerStep: Int = 1
    /// Stored under its original name so workouts saved by earlier versions keep loading.
    @Attribute(originalName: "restPerSet") var restPerStep: Int = 10
    var plan: [Int] = []
    var stepsDone: Int = 0
    var stepsTotal: Int = 0
    var reps: Int = 0
    var durationSec: Int = 0
    var note: String = ""

    init(recordID: String, date: Date, name: String, mode: String, steps: Int, repsPerStep: Int,
         restPerStep: Int, plan: [Int], stepsDone: Int, stepsTotal: Int, reps: Int,
         durationSec: Int, note: String = "") {
        self.recordID = recordID
        self.date = date
        self.name = name
        self.mode = mode
        self.steps = steps
        self.repsPerStep = repsPerStep
        self.restPerStep = restPerStep
        self.plan = plan
        self.stepsDone = stepsDone
        self.stepsTotal = stepsTotal
        self.reps = reps
        self.durationSec = durationSec
        self.note = note
    }

    convenience init(state: WorkoutState, savedAt: Date) {
        let s = state.settings
        self.init(
            recordID: "w\(Int64(savedAt.timeIntervalSince1970 * 1000))",
            date: savedAt,
            name: s.planName,
            mode: s.progression.rawValue,
            steps: s.steps,
            repsPerStep: s.repsPerStep,
            restPerStep: s.restPerStep,
            plan: state.plan.map(\.reps),
            stepsDone: state.log.count,
            stepsTotal: state.totalSteps,
            reps: state.totalReps,
            durationSec: state.durationSeconds(at: savedAt)
        )
    }
}

enum Persistence {
    private static let log = Logger(category: "storage")

    /// True if the history store couldn't be opened and workouts are only kept until the app closes.
    private(set) static var isTemporary = false

    @MainActor static let container: ModelContainer = {
        do {
            return try ModelContainer(for: WorkoutRecord.self)
        } catch {
            log.error("Could not open history store: \(error.localizedDescription, privacy: .public)")
            isTemporary = true
            // Last resort so the timer still works: keep history in memory only.
            do {
                return try ModelContainer(for: WorkoutRecord.self,
                                          configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            } catch {
                fatalError("Could not create even an in-memory history store: \(error)")
            }
        }
    }()
}
