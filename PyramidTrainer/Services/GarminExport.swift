import Foundation

/// Turns a saved workout into a Garmin .FIT activity file: a strength training
/// workout with one set per exercise in each pyramid step and a rest set between steps.
/// Garmin Connect imports these at connect.garmin.com → Import Data.
enum GarminExport {
    /// A set as it goes into the file. `reps` is nil for a rest.
    struct WorkoutSet: Equatable {
        var start: Date
        var duration: TimeInterval
        var reps: Int?
        var exercise: Exercise = .none
        var end: Date { start.addingTimeInterval(duration) }
    }

    /// The sets of a saved workout: for each step, one set per exercise, then the rest.
    static func sets(for record: WorkoutRecord) -> [WorkoutSet] {
        let list = record.exercises
        return stepSets(for: record).flatMap { split($0, into: list) }
    }

    /// One step's set → one set per exercise, back to back. The app only knows when
    /// the whole step ended, so the step's time is shared out by reps.
    static func split(_ set: WorkoutSet, into list: [ExerciseEntry]) -> [WorkoutSet] {
        guard let reps = set.reps else { return [set] }
        let perLevel = list.reduce(0) { $0 + $1.repsPerStep }
        guard list.count > 1, perLevel > 0, reps > 0, reps % perLevel == 0 else {
            var one = set
            one.exercise = list.count == 1 ? list[0].exercise : .none
            return [one]
        }
        let level = reps / perLevel
        var t = set.start
        return list.enumerated().map { i, e in
            let n = level * e.repsPerStep
            // The last one ends exactly where the step ended.
            let d = i == list.count - 1 ? set.end.timeIntervalSince(t) : set.duration * Double(n) / Double(reps)
            defer { t = t.addingTimeInterval(d) }
            return WorkoutSet(start: t, duration: d, reps: n, exercise: e.exercise)
        }
    }

    /// One set per step, from the recorded step times when there are any.
    /// Workouts saved by earlier versions have none, so their times are
    /// rebuilt from the plan, ending when the workout was saved.
    private static func stepSets(for record: WorkoutRecord) -> [WorkoutSet] {
        let log = record.stepLog
        guard !log.isEmpty else { return estimatedSets(for: record) }

        // If the date was edited, move every step by the same amount.
        let shift = record.date.timeIntervalSince(record.originalDate ?? record.date)
        // When each rest ended. Workouts saved before this was recorded fall back to
        // the planned rest (level × rest per step), never running into the next step.
        let restEnds: [Date?] = log.indices.map { i in
            if let end = log[i].restEndedAt { return end }
            guard i + 1 < log.count else { return nil }
            let level = log[i].reps / max(1, record.repsPerStep)
            let planned = log[i].at.addingTimeInterval(TimeInterval(level * record.restPerStep))
            return min(planned, log[i + 1].at.addingTimeInterval(-1))
        }
        var sets: [WorkoutSet] = []
        for (i, step) in log.enumerated() {
            // When the reps started: when the previous rest ended. For the first step
            // that isn't known, so it's estimated from the reps.
            let start = i == 0
                ? step.at.addingTimeInterval(-estimatedDuration(reps: step.reps))
                : (restEnds[i - 1] ?? log[i - 1].at)
            sets.append(WorkoutSet(start: start, duration: max(1, step.at.timeIntervalSince(start)), reps: step.reps))
            if let restEnd = restEnds[i], restEnd > step.at {
                sets.append(WorkoutSet(start: step.at, duration: restEnd.timeIntervalSince(step.at), reps: nil))
            }
        }
        return sets.map { WorkoutSet(start: $0.start.addingTimeInterval(shift), duration: $0.duration, reps: $0.reps) }
    }

    private static func estimatedSets(for record: WorkoutRecord) -> [WorkoutSet] {
        let done = Array(record.plan.prefix(record.stepsDone))
        var pieces: [(duration: TimeInterval, reps: Int?)] = []
        for (i, reps) in done.enumerated() {
            pieces.append((estimatedDuration(reps: reps), reps))
            let level = reps / max(1, record.repsPerStep)
            if i < done.count - 1 {
                pieces.append((TimeInterval(level * record.restPerStep), nil))
            }
        }
        var t = record.date.addingTimeInterval(-pieces.reduce(0) { $0 + $1.duration })
        return pieces.map { piece in
            defer { t = t.addingTimeInterval(piece.duration) }
            return WorkoutSet(start: t, duration: piece.duration, reps: piece.reps)
        }
    }

    private static func estimatedDuration(reps: Int) -> TimeInterval {
        TimeInterval(max(1, reps * PyramidPlan.estimatedSecondsPerRep))
    }

    static let exportFolderName = "Garmin Export"

    /// Garmin Connect's web page for uploading activity files.
    static let importPage = URL(string: "https://connect.garmin.com/app/import-data")!

    /// "Pyramid PT 2026-12-01 10-24.fit"
    static func fileName(for record: WorkoutRecord) -> String {
        let start = sets(for: record).first?.start ?? record.date
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH-mm"
        return "Pyramid PT \(f.string(from: start)).fit"
    }

    /// The finished .FIT file.
    static func fitData(for record: WorkoutRecord) -> Data {
        fitData(sets: sets(for: record))
    }

    /// Saves the .FIT file where the Files app (and Garmin's web upload page) can
    /// find it: Files › On My iPhone › Pyramid PT › Garmin Export.
    static func writeFile(for record: WorkoutRecord) throws -> URL {
        let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        let folder = documents.appendingPathComponent(exportFolderName, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(fileName(for: record))
        try fitData(for: record).write(to: url, options: .atomic)
        return url
    }

    static func fitData(sets: [WorkoutSet], timeZone: TimeZone = .current) -> Data {
        var fit = FITWriter()
        guard let first = sets.first, let last = sets.last else { return fit.finish() }
        let start = first.start
        let end = last.end
        let elapsedMs = UInt32(max(0, end.timeIntervalSince(start)) * 1000)

        fit.message(.fileID, [
            .enumValue(0, 4),                       // type: activity
            .uint16(1, 255),                        // manufacturer: development
            .uint16(2, 0),                          // product
            .uint32z(3, 1),                         // serial number
            .time(4, start),                        // time created
        ])
        fit.message(.event, [.time(253, start), .enumValue(0, 0), .enumValue(1, 0)])   // timer start
        fit.message(.record, [.time(253, start)])

        for (i, set) in sets.enumerated() {
            // Rest sets and sets without an exercise leave it empty (0xFFFF = none).
            let exerciseCode = set.reps == nil ? nil : set.exercise.garminCode
            fit.message(.set, [
                .time(254, set.end),                                // timestamp
                .time(6, set.start),                                // start time
                .uint32(0, UInt32(set.duration * 1000)),            // duration, ms
                .uint16(3, set.reps.map { UInt16(clamping: $0) } ?? 0xFFFF), // reps (none for rest)
                .uint8(5, set.reps == nil ? 0 : 1),                 // set type: rest / active
                .uint16(10, UInt16(clamping: i)),                   // message index
                .uint16(7, exerciseCode?.category ?? 0xFFFF),       // exercise category
                .uint16(8, exerciseCode?.name ?? 0xFFFF),           // exercise within it
            ])
        }

        fit.message(.record, [.time(253, end)])
        fit.message(.event, [.time(253, end), .enumValue(0, 0), .enumValue(1, 4)])     // timer stop all
        fit.message(.lap, [
            .time(253, end), .enumValue(0, 9), .enumValue(1, 1),    // lap, stop
            .time(2, start),
            .uint32(7, elapsedMs), .uint32(8, elapsedMs),           // elapsed, timer time
            .enumValue(25, 10), .enumValue(39, 20),                 // sport: training, sub sport: strength
            .uint16(254, 0),
        ])
        fit.message(.session, [
            .time(253, end), .enumValue(0, 8), .enumValue(1, 1),    // session, stop
            .time(2, start),
            .enumValue(5, 10), .enumValue(6, 20),                   // sport: training, sub sport: strength
            .uint32(7, elapsedMs), .uint32(8, elapsedMs),
            .uint16(25, 0), .uint16(26, 1),                         // first lap, number of laps
            .uint16(254, 0),
        ])
        let local = UInt32(Int64(FITWriter.seconds(end)) + Int64(timeZone.secondsFromGMT(for: end)))
        fit.message(.activity, [
            .time(253, end),
            .uint32(0, elapsedMs),                                  // total timer time
            .uint16(1, 1),                                          // number of sessions
            .enumValue(2, 0),                                       // type: manual
            .enumValue(3, 26), .enumValue(4, 1),                    // activity, stop
            .uint32(5, local),                                      // local time
        ])
        return fit.finish()
    }
}

/// Minimal writer for Garmin's FIT file format (protocol 2.0, little-endian).
struct FITWriter {
    enum Message: UInt16 {
        case fileID = 0, session = 18, lap = 19, record = 20, event = 21, activity = 34, set = 225
    }

    enum Field {
        case enumValue(UInt8, UInt8)
        case uint8(UInt8, UInt8)
        case uint16(UInt8, UInt16)
        case uint32(UInt8, UInt32)
        case uint32z(UInt8, UInt32)
        case time(UInt8, Date)

        var number: UInt8 {
            switch self {
            case .enumValue(let n, _), .uint8(let n, _), .uint16(let n, _),
                 .uint32(let n, _), .uint32z(let n, _), .time(let n, _): n
            }
        }

        /// (size in bytes, FIT base type)
        var layout: (UInt8, UInt8) {
            switch self {
            case .enumValue: (1, 0x00)
            case .uint8: (1, 0x02)
            case .uint16: (2, 0x84)
            case .uint32, .time: (4, 0x86)
            case .uint32z: (4, 0x8C)
            }
        }
    }

    /// FIT times count seconds from 1989-12-31 00:00 UTC.
    static func seconds(_ date: Date) -> UInt32 {
        UInt32(clamping: Int64(date.timeIntervalSince1970.rounded()) - 631_065_600)
    }

    private var records = Data()
    /// Field layout last defined for each local message type.
    private var definitions: [UInt8: [UInt8]] = [:]
    private var localTypes: [UInt16: UInt8] = [:]

    mutating func message(_ message: Message, _ fields: [Field]) {
        let local = localTypes[message.rawValue] ?? {
            let next = UInt8(localTypes.count)
            localTypes[message.rawValue] = next
            return next
        }()
        let signature = [UInt8(truncatingIfNeeded: message.rawValue), UInt8(message.rawValue >> 8)]
            + fields.flatMap { [$0.number, $0.layout.0, $0.layout.1] }
        if definitions[local] != signature {
            definitions[local] = signature
            records.append(0x40 | local)        // definition message header
            records.append(0)                   // reserved
            records.append(0)                   // little-endian
            records.append(contentsOf: signature.prefix(2))
            records.append(UInt8(fields.count))
            records.append(contentsOf: signature.dropFirst(2))
        }
        records.append(local)                   // data message header
        for field in fields {
            switch field {
            case .enumValue(_, let v), .uint8(_, let v): records.append(v)
            case .uint16(_, let v): records.appendLE(v)
            case .uint32(_, let v), .uint32z(_, let v): records.appendLE(v)
            case .time(_, let d): records.appendLE(Self.seconds(d))
            }
        }
    }

    /// Header + records + CRC.
    func finish() -> Data {
        var header = Data([14, 0x20])           // header size, protocol 2.0
        header.appendLE(UInt16(2132))           // profile version 21.32
        header.appendLE(UInt32(records.count))
        header.append(contentsOf: Array(".FIT".utf8))
        header.appendLE(Self.crc(header))
        var file = header + records
        file.appendLE(Self.crc(file))
        return file
    }

    static func crc(_ data: Data) -> UInt16 {
        let table: [UInt16] = [0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
                               0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400]
        var crc: UInt16 = 0
        for byte in data {
            var tmp = table[Int(crc & 0xF)]
            crc = (crc >> 4) & 0x0FFF
            crc = crc ^ tmp ^ table[Int(byte & 0xF)]
            tmp = table[Int(crc & 0xF)]
            crc = (crc >> 4) & 0x0FFF
            crc = crc ^ tmp ^ table[Int(byte >> 4)]
        }
        return crc
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
