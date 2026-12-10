import Foundation
import Testing
@testable import PyramidTrainer

private let t0 = Date(timeIntervalSince1970: 1_796_139_000)

/// The worked example run with fixed timings: 5 s of reps per step, rests on time.
private func finishedWorkedExample(
    _ settings: PyramidSettings = PyramidSettings(restPerStep: 10, steps: 3, repsPerStep: 1, progression: .both)
) -> WorkoutState {
    var s = WorkoutState(settings: settings)
    var now = t0
    while !s.isDone {
        s.completeStep(at: now)
        if let end = s.restEnd { now = end; s.advance(to: now) }
        now = now.addingTimeInterval(5)
    }
    return s
}

/// Reads a FIT file back into (message number, [field number: value]) pairs.
private func decode(_ data: Data) throws -> [(UInt16, [UInt8: UInt64])] {
    let bytes = [UInt8](data)
    let headerSize = Int(bytes[0])
    let dataSize = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
    var i = headerSize
    var definitions: [UInt8: (UInt16, [(UInt8, Int)])] = [:]
    var messages: [(UInt16, [UInt8: UInt64])] = []
    while i < headerSize + dataSize {
        let header = bytes[i]; i += 1
        let local = header & 0x0F
        if header & 0x40 != 0 {
            let global = UInt16(bytes[i + 2]) | UInt16(bytes[i + 3]) << 8
            let count = Int(bytes[i + 4]); i += 5
            var fields: [(UInt8, Int)] = []
            for _ in 0..<count { fields.append((bytes[i], Int(bytes[i + 1]))); i += 3 }
            definitions[local] = (global, fields)
        } else {
            let (global, fields) = try #require(definitions[local])
            var values: [UInt8: UInt64] = [:]
            for (number, size) in fields {
                var v: UInt64 = 0
                for b in 0..<size { v |= UInt64(bytes[i + b]) << (8 * b) }
                values[number] = v
                i += size
            }
            messages.append((global, values))
        }
    }
    #expect(i == headerSize + dataSize)
    return messages
}

struct GarminExportTests {
    @Test func restEndTimesAreRecorded() {
        let s = finishedWorkedExample()
        #expect(s.log.map(\.restEndedAt) == [
            t0.addingTimeInterval(10), t0.addingTimeInterval(35), t0.addingTimeInterval(70),
            t0.addingTimeInterval(95), nil,
        ])
    }

    @Test func skippedRestRecordsWhenItWasSkipped() {
        var s = WorkoutState(settings: PyramidSettings())
        s.completeStep(at: t0)
        s.skipRest(at: t0.addingTimeInterval(4))
        #expect(s.log[0].restEndedAt == t0.addingTimeInterval(4))
    }

    @Test func setsFollowWhatHappened() {
        let record = WorkoutRecord(state: finishedWorkedExample(), savedAt: t0.addingTimeInterval(200))
        let sets = GarminExport.sets(for: record)
        #expect(sets.map(\.reps) == [1, nil, 2, nil, 3, nil, 2, nil, 1])
        // Reps took 5 s each (the first is estimated at 3 s a rep); rests 10, 20, 30, 20.
        #expect(sets.map(\.duration) == [3, 10, 5, 20, 5, 30, 5, 20, 5])
        #expect(sets.first?.start == t0.addingTimeInterval(-3))
        // Back to back, no gaps.
        for (a, b) in zip(sets, sets.dropFirst()) { #expect(a.end == b.start) }
    }

    @Test func stepTimesWithoutRestEndsUseThePlannedRest() {
        // Saved by a test build that logged step times but not when rests ended.
        let record = WorkoutRecord(state: finishedWorkedExample(), savedAt: t0.addingTimeInterval(200))
        var log = record.stepLog
        for i in log.indices { log[i].restEndedAt = nil }
        log[2].at = log[1].at.addingTimeInterval(12)  // rest of 20 cut short by an early tap
        record.stepLogData = try? JSONEncoder().encode(log)
        let sets = GarminExport.sets(for: record)
        #expect(sets.map(\.reps) == [1, nil, 2, nil, 3, nil, 2, nil, 1])
        #expect(sets.map(\.duration) == [3, 10, 5, 11, 1, 30, 18, 20, 5])
        for (a, b) in zip(sets, sets.dropFirst()) { #expect(a.end == b.start) }
    }

    @Test func editingTheDateMovesTheSets() {
        let record = WorkoutRecord(state: finishedWorkedExample(), savedAt: t0.addingTimeInterval(200))
        let before = GarminExport.sets(for: record)
        record.date = record.date.addingTimeInterval(-86_400)
        let after = GarminExport.sets(for: record)
        #expect(zip(before, after).allSatisfy { $0.start.addingTimeInterval(-86_400) == $1.start })
    }

    @Test func olderWorkoutsWithoutStepTimesAreRebuiltFromThePlan() {
        let saved = t0.addingTimeInterval(500)
        let record = WorkoutRecord(recordID: "w1", date: saved, name: "Up & down pyramid · 3 steps",
                                   mode: "both", steps: 3, repsPerStep: 1, restPerStep: 10,
                                   plan: [1, 2, 3, 2, 1], stepsDone: 3, stepsTotal: 5, reps: 6, durationSec: 0)
        let sets = GarminExport.sets(for: record)
        #expect(sets.map(\.reps) == [1, nil, 2, nil, 3])
        #expect(sets.map(\.duration) == [3, 10, 6, 20, 9])
        #expect(sets.last?.end == saved)
    }

    @Test func fileIsWellFormed() throws {
        let record = WorkoutRecord(state: finishedWorkedExample(), savedAt: t0.addingTimeInterval(200))
        let data = GarminExport.fitData(for: record)
        let bytes = [UInt8](data)

        #expect(bytes[0] == 14)
        #expect(Array(bytes[8..<12]) == Array(".FIT".utf8))
        let dataSize = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
        #expect(bytes.count == 14 + dataSize + 2)
        // A FIT CRC run over data that ends with its own CRC comes out zero.
        #expect(FITWriter.crc(data.prefix(14)) == 0)
        #expect(FITWriter.crc(data) == 0)

        if let out = ProcessInfo.processInfo.environment["PT_FIT_OUT"] {
            try data.write(to: URL(fileURLWithPath: out))
        }
    }

    @Test func fileHasTheRightMessages() throws {
        let record = WorkoutRecord(state: finishedWorkedExample(), savedAt: t0.addingTimeInterval(200))
        let messages = try decode(GarminExport.fitData(for: record))
        let fitStart = UInt64(FITWriter.seconds(t0.addingTimeInterval(-3)))
        let fitEnd = UInt64(FITWriter.seconds(t0.addingTimeInterval(100)))

        let fileID = try #require(messages.first)
        #expect(fileID.0 == 0 && fileID.1[0] == 4)                  // activity file

        let sets = messages.filter { $0.0 == 225 }
        #expect(sets.map { $0.1[3] } == [1, 0xFFFF, 2, 0xFFFF, 3, 0xFFFF, 2, 0xFFFF, 1])   // reps
        #expect(sets.map { $0.1[5] } == [1, 0, 1, 0, 1, 0, 1, 0, 1])   // active / rest
        #expect(sets.first?.1[6] == fitStart)

        let session = try #require(messages.first { $0.0 == 18 })
        #expect(session.1[5] == 10 && session.1[6] == 20)            // training / strength
        #expect(session.1[2] == fitStart && session.1[253] == fitEnd)
        #expect(session.1[7] == 103_000)                             // 103 s in ms

        #expect(messages.filter { $0.0 == 19 }.count == 1)           // one lap
        #expect(messages.last?.0 == 34)                              // activity last
    }

    @Test func repSetsCarryTheExercise() throws {
        let settings = PyramidSettings(restPerStep: 10, steps: 3,
                                       exercises: [ExerciseEntry(exercise: .pushUps, repsPerStep: 1)], progression: .both)
        let record = WorkoutRecord(state: finishedWorkedExample(settings), savedAt: t0.addingTimeInterval(200))
        let sets = try decode(GarminExport.fitData(for: record)).filter { $0.0 == 225 }
        let none: UInt64 = 0xFFFF
        #expect(sets.map { $0.1[7] } == [22, none, 22, none, 22, none, 22, none, 22])   // push_up category
        #expect(sets.map { $0.1[8] } == [77, none, 77, none, 77, none, 77, none, 77])   // push_up
    }

    @Test func noExerciseLeavesItEmpty() throws {
        let record = WorkoutRecord(state: finishedWorkedExample(), savedAt: t0.addingTimeInterval(200))
        #expect(record.exercises == [ExerciseEntry(exercise: .none, repsPerStep: 1)])
        let sets = try decode(GarminExport.fitData(for: record)).filter { $0.0 == 225 }
        #expect(sets.allSatisfy { $0.1[7] == 0xFFFF && $0.1[8] == 0xFFFF })
    }

    @Test func supersetStepsBecomeOneSetPerExercise() throws {
        // 1 pull-up + 2 burpees per level, up to 2 steps: steps of 3 and 6 reps.
        let settings = PyramidSettings(restPerStep: 10, steps: 2, exercises: [
            ExerciseEntry(exercise: .pullUps, repsPerStep: 1),
            ExerciseEntry(exercise: .burpees, repsPerStep: 2),
        ], progression: .up)
        let record = WorkoutRecord(state: finishedWorkedExample(settings), savedAt: t0.addingTimeInterval(200))
        let sets = GarminExport.sets(for: record)
        #expect(sets.map(\.reps) == [1, 2, nil, 2, 4])
        #expect(sets.map(\.exercise) == [.pullUps, .burpees, .none, .pullUps, .burpees])
        // Step 1 is estimated at 9 s (3 reps), step 2 took 5 s: shared out by reps.
        #expect(sets.map { ($0.duration * 1000).rounded() } == [3000, 6000, 10000, 1667, 3333])
        for (a, b) in zip(sets, sets.dropFirst()) { #expect(abs(a.end.timeIntervalSince(b.start)) < 0.001) }

        let fit = try decode(GarminExport.fitData(for: record)).filter { $0.0 == 225 }
        #expect(fit.map { $0.1[7] } == [21, 29, 0xFFFF, 21, 29])       // pull_up, total_body
        #expect(fit.map { $0.1[8] } == [38, 0, 0xFFFF, 38, 0])         // pull_up, burpee
        #expect(fit.map { $0.1[3] } == [1, 2, 0xFFFF, 2, 4])           // reps
    }

    @Test func savedCardTotalsPerExercise() {
        let settings = PyramidSettings(restPerStep: 10, steps: 3, exercises: [
            ExerciseEntry(exercise: .pullUps, repsPerStep: 1),
            ExerciseEntry(exercise: .burpees, repsPerStep: 2),
        ], progression: .both)
        let record = WorkoutRecord(state: finishedWorkedExample(settings), savedAt: t0.addingTimeInterval(200))
        #expect(record.reps == 27)
        #expect(record.repsByExercise.map(\.reps) == [9, 18])
    }

    @Test func olderPreferencesStillLoad() throws {
        let old = Data(#"{"soundOn":false}"#.utf8)
        let p = try JSONDecoder().decode(Preferences.self, from: old)
        #expect(p.soundOn == false && p.saveToHealth == true)
    }

    @Test func fileName() {
        let record = WorkoutRecord(state: finishedWorkedExample(), savedAt: t0.addingTimeInterval(200))
        #expect(GarminExport.fileName(for: record).hasPrefix("Pyramid PT 2026-"))
        #expect(GarminExport.fileName(for: record).hasSuffix(".fit"))
    }
}
