import Foundation
import Testing
@testable import PyramidTrainer

private let t0 = Date(timeIntervalSince1970: 1_796_139_000)

private func settings(rest: Int = 10, steps: Int = 3, reps: Int = 1, _ p: Progression = .both) -> PyramidSettings {
    PyramidSettings(restPerStep: rest, steps: steps, repsPerStep: reps, progression: p)
}

struct PyramidPlanTests {
    @Test func workedExample() {
        // 10 s rest, 3 steps, 1 rep per step, up & down. No rest after the final step.
        let plan = PyramidPlan.steps(for: settings())
        #expect(plan.map(\.reps) == [1, 2, 3, 2, 1])
        #expect(plan.map(\.rest) == [10, 20, 30, 20, 0])
        #expect(plan.map(\.rest).reduce(0, +) == 80)
    }

    @Test func levelsForEachProgression() {
        #expect(PyramidPlan.levels(steps: 4, progression: .up) == [1, 2, 3, 4])
        #expect(PyramidPlan.levels(steps: 4, progression: .down) == [4, 3, 2, 1])
        #expect(PyramidPlan.levels(steps: 5, progression: .both) == [1, 2, 3, 4, 5, 4, 3, 2, 1])
    }

    @Test func peakHappensOnce() {
        let levels = PyramidPlan.levels(steps: 3, progression: .both)
        #expect(levels == [1, 2, 3, 2, 1])
        #expect(levels.filter { $0 == 3 }.count == 1)
    }

    @Test func repsPerStepDoesNotChangeRest() {
        let plan = PyramidPlan.steps(for: settings(reps: 5))
        #expect(plan.map(\.reps) == [5, 10, 15, 10, 5])
        #expect(plan.map(\.rest) == [10, 20, 30, 20, 0])
    }

    @Test func singleStep() {
        for p in Progression.allCases {
            let plan = PyramidPlan.steps(for: settings(steps: 1, p))
            #expect(plan == [PyramidStep(level: 1, reps: 1, rest: 0)])
        }
    }

    @Test func downOnlyRests() {
        let plan = PyramidPlan.steps(for: settings(rest: 15, steps: 3, .down))
        #expect(plan.map(\.reps) == [3, 2, 1])
        #expect(plan.map(\.rest) == [45, 30, 0])
    }

    @Test func settingsAreClamped() {
        let s = PyramidSettings(restPerStep: 0, steps: 99, repsPerStep: -3, progression: .up).clamped()
        #expect(s.restPerStep == 1)
        #expect(s.steps == 20)
        #expect(s.repsPerStep == 1)
    }

    @Test func totalsAndEstimate() {
        // The screenshot case: 10 steps up & down, 1 rep per step, 10 s rest.
        let big = settings(steps: 10)
        #expect(PyramidPlan.totals(for: big) == PyramidPlan.Totals(steps: 19, reps: 100, restSeconds: 990))
        // 990 s rest + 100 reps × 3 s = 1290 s ≈ 22 min.
        #expect(PyramidPlan.estimatedMinutes(for: big) == 22)
        // Worked example: 80 s rest + 9 reps × 3 s = 107 s ≈ 2 min.
        #expect(PyramidPlan.totals(for: settings()) == PyramidPlan.Totals(steps: 5, reps: 9, restSeconds: 80))
        #expect(PyramidPlan.estimatedMinutes(for: settings()) == 2)
        // Never shows 0 min.
        #expect(PyramidPlan.estimatedMinutes(for: settings(rest: 1, steps: 1)) == 1)
    }

    @Test func loadsSettingsSavedByEarlierVersions() throws {
        // Earlier versions stored "rest per step" under the key "restPerSet".
        let old = Data(#"{"restPerSet":15,"steps":4,"repsPerStep":2,"progression":"up"}"#.utf8)
        let s = try JSONDecoder().decode(PyramidSettings.self, from: old)
        #expect(s == PyramidSettings(restPerStep: 15, steps: 4, repsPerStep: 2, progression: .up))
    }

    @Test func planName() {
        #expect(settings(steps: 5).planName == "Up & down pyramid · 5 steps")
        #expect(settings(steps: 4, .up).planName == "Up pyramid · 4 steps")
        #expect(settings(steps: 1, .down).planName == "Down pyramid · 1 step")
    }
}

struct WorkoutStateTests {
    @Test func runsWorkedExampleEndToEnd() {
        var s = WorkoutState(settings: settings())
        var now = t0
        var rests: [TimeInterval] = []

        while !s.isDone {
            #expect(s.phase == .work)
            let r1 = s.completeStep(at: now)
            #expect(r1)
            if let end = s.restEnd {
                rests.append(end.timeIntervalSince(now))
                // Not over a moment before the end…
                let r2 = s.advance(to: end.addingTimeInterval(-0.01))
                #expect(!r2)
                // …over exactly at the end.
                now = end
                let r3 = s.advance(to: now)
                #expect(r3)
            }
            now = now.addingTimeInterval(5) // time spent doing reps
        }

        #expect(rests == [10, 20, 30, 20])
        #expect(s.log.map(\.reps) == [1, 2, 3, 2, 1])
        #expect(s.log.map(\.number) == [1, 2, 3, 4, 5])
        #expect(s.totalReps == 9)
        #expect(s.startedAt == t0)
        #expect(s.finishedAt != nil)
    }

    @Test func lastStepFinishesWithoutRest() {
        var s = WorkoutState(settings: settings(steps: 1))
        let r4 = s.completeStep(at: t0)
        #expect(r4)
        #expect(s.isDone)
        #expect(s.restEnd == nil)
        #expect(s.finishedAt == t0)
        #expect(s.durationSeconds(at: t0.addingTimeInterval(500)) == 0)
    }

    @Test func remainingComesFromEndTime() {
        var s = WorkoutState(settings: settings())
        s.completeStep(at: t0)
        #expect(s.remaining(at: t0.addingTimeInterval(3.5)) == 6.5)
        #expect(s.remaining(at: t0.addingTimeInterval(60)) == 0)
        #expect(s.restProgress(at: t0.addingTimeInterval(5)) == 0.5)
    }

    @Test func longLockOnlyMovesOneStep() {
        var s = WorkoutState(settings: settings())
        s.completeStep(at: t0)
        // Phone locked for 10 minutes: the rest is over, but step 2 waits for the user.
        let r5 = s.advance(to: t0.addingTimeInterval(600))
        #expect(r5)
        #expect(s.index == 1)
        #expect(s.phase == .work)
        let r6 = s.advance(to: t0.addingTimeInterval(1200))
        #expect(!r6)
    }

    @Test func skipRest() {
        var s = WorkoutState(settings: settings())
        s.completeStep(at: t0)
        let r7 = s.skipRest(at: t0.addingTimeInterval(2))
        #expect(r7)
        #expect(s.index == 1)
        #expect(s.phase == .work)
        let r8 = s.skipRest(at: t0.addingTimeInterval(3))
        #expect(!r8)
    }

    @Test func completeDuringRestDoesNothing() {
        var s = WorkoutState(settings: settings())
        s.completeStep(at: t0)
        let r9 = s.completeStep(at: t0.addingTimeInterval(1))
        #expect(!r9)
        #expect(s.log.count == 1)
    }

    @Test func durationIsFirstTapToLastTap() {
        var s = WorkoutState(settings: settings(steps: 2, .up))
        s.completeStep(at: t0)
        #expect(s.durationSeconds(at: t0.addingTimeInterval(4)) == 4)
        s.skipRest(at: t0.addingTimeInterval(5))
        s.completeStep(at: t0.addingTimeInterval(42))
        #expect(s.isDone)
        #expect(s.durationSeconds(at: t0.addingTimeInterval(900)) == 42)
    }

    @Test func survivesSaveAndRestore() throws {
        var s = WorkoutState(settings: settings(rest: 7, steps: 4, reps: 2, .up))
        s.completeStep(at: t0)
        let data = try JSONEncoder().encode(s)
        let back = try JSONDecoder().decode(WorkoutState.self, from: data)
        #expect(back == s)
        #expect(back.restEnd == t0.addingTimeInterval(7))
    }
}

struct CountdownTests {
    @Test func startsThreeSecondsBeforeEnd() {
        #expect(Countdown.startTime(forRestEnding: t0) == t0.addingTimeInterval(-3))
    }

    @Test func clipOffset() {
        #expect(Countdown.clipOffset(remaining: 3) == 0)
        #expect(Countdown.clipOffset(remaining: 10) == 0)
        #expect(Countdown.clipOffset(remaining: 1) == 2)
        #expect(Countdown.clipOffset(remaining: 0) == nil)
    }
}

struct FormatTests {
    @Test func clock() {
        #expect(Format.clock(9.2) == "10")
        #expect(Format.clock(0) == "0")
        #expect(Format.clock(65) == "1:05")
        #expect(Format.clock(-4) == "0")
    }

    @Test func duration() {
        #expect(Format.duration(508) == "8m 28s")
        #expect(Format.duration(45) == "45s")
    }

    @Test func minutesSeconds() {
        #expect(Format.minutesSeconds(990) == "16:30")
        #expect(Format.minutesSeconds(45) == "0:45")
        #expect(Format.minutesSeconds(80) == "1:20")
    }

    @Test func reps() {
        #expect(Format.reps(1) == "1 rep")
        #expect(Format.reps(3) == "3 reps")
    }

    @Test func supersetRepsAddUpAndRestIsUnchanged() {
        let s = PyramidSettings(restPerStep: 10, steps: 3, exercises: [
            ExerciseEntry(exercise: .pullUps, repsPerStep: 1),
            ExerciseEntry(exercise: .burpees, repsPerStep: 1),
        ], progression: .both)
        #expect(PyramidPlan.steps(for: s).map(\.reps) == [2, 4, 6, 4, 2])
        #expect(PyramidPlan.steps(for: s).map(\.rest) == [10, 20, 30, 20, 0])
        #expect(s.describe(level: 2) == "2 pull-ups + 2 burpees")
        #expect(s.describe(level: 1) == "1 pull-up + 1 burpee")
    }

    @Test func describeIsNilWithoutExercises() {
        #expect(PyramidSettings().describe(level: 2) == nil)
        let one = PyramidSettings(restPerStep: 10, steps: 3,
                                  exercises: [ExerciseEntry(exercise: .dips, repsPerStep: 2)], progression: .up)
        #expect(one.describe(level: 3) == "6 dips")
    }

    @Test func renamingAnExerciseIsTheSameWorkout() {
        var a = PyramidSettings()
        var b = a
        b.exercises[0].exercise = .squats
        #expect(a.sameWorkout(as: b))
        a.exercises[0].repsPerStep = 2
        #expect(!a.sameWorkout(as: b))
        b.exercises.append(ExerciseEntry())
        #expect(!PyramidSettings().sameWorkout(as: b))
    }

    @Test func exerciseListIsClamped() {
        let many = Array(repeating: ExerciseEntry(exercise: .pushUps, repsPerStep: 99), count: 6)
        let s = PyramidSettings(restPerStep: 10, steps: 3, exercises: many, progression: .up).clamped()
        #expect(s.exercises.count == PyramidSettings.maxExercises)
        #expect(s.exercises.allSatisfy { $0.repsPerStep == PyramidSettings.repsRange.upperBound })
        #expect(PyramidSettings(restPerStep: 10, steps: 3, exercises: [], progression: .up).clamped().exercises.count == 1)
    }

    @Test func supersetSettingsRoundTrip() throws {
        let s = PyramidSettings(restPerStep: 15, steps: 4, exercises: [
            ExerciseEntry(exercise: .chinUps, repsPerStep: 1),
            ExerciseEntry(exercise: .lunges, repsPerStep: 3),
        ], progression: .down)
        let back = try JSONDecoder().decode(PyramidSettings.self, from: JSONEncoder().encode(s))
        #expect(back == s)
    }

    @Test func lockScreenShowsTheExerciseSplit() {
        let settings = PyramidSettings(restPerStep: 10, steps: 3, exercises: [
            ExerciseEntry(exercise: .pullUps, repsPerStep: 1),
            ExerciseEntry(exercise: .burpees, repsPerStep: 1),
        ], progression: .both)
        var s = WorkoutState(settings: settings)
        let t = Date(timeIntervalSince1970: 1_796_139_000)
        #expect(PyramidActivityAttributes.ContentState(s).detail == "1 pull-up + 1 burpee")
        s.completeStep(at: t)
        let resting = PyramidActivityAttributes.ContentState(s)
        #expect(resting.phase == .rest && resting.detail == "2 pull-ups + 2 burpees")   // the next step
        #expect(PyramidActivityAttributes.ContentState(WorkoutState(settings: PyramidSettings())).detail == nil)
        #expect(resting.compactReps == "2+2")
        #expect(PyramidActivityAttributes.ContentState(WorkoutState(settings: PyramidSettings())).compactReps == "1")
    }

    @Test func lockScreenStateWithoutDetailStillDecodes() throws {
        let old = Data(#"{"phase":"work","stepNumber":2,"reps":4,"totalReps":2}"#.utf8)
        let state = try JSONDecoder().decode(PyramidActivityAttributes.ContentState.self, from: old)
        #expect(state.reps == 4 && state.detail == nil)
    }
}
