import AVFoundation
import os

/// Plays the single 3-second 3-2-1 clip over whatever else is playing.
///
/// iOS won't let an app in the background *start* audio, and won't let it pause
/// other apps' audio either. So during a workout the app keeps its audio session
/// open in "mix with others" mode from the moment you tap Complete step (on
/// screen). With the session already open, the countdown can play while the
/// phone is locked, over your music.
@MainActor
final class CountdownAudio: NSObject, AVAudioPlayerDelegate {
    private let log = Logger(category: "audio")
    private let clip = CountdownClip.makeWAV()
    private var player: AVAudioPlayer?
    private var sessionActive = false

    private var session: AVAudioSession { .sharedInstance() }

    /// Opens the session for a workout. Call while the app is on screen.
    func arm() {
        guard !sessionActive else { return }
        do {
            // `.playback` plays with the ringer switch off; `.mixWithOthers` leaves other audio alone.
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            sessionActive = true
        } catch {
            log.error("Audio session failed to open: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Closes the session at the end of a workout.
    func disarm() {
        stop()
        guard sessionActive else { return }
        sessionActive = false
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            log.error("Audio session failed to close: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Starts the clip `offset` seconds in (more than 0 when the rest is shorter than 3 s).
    func play(from offset: TimeInterval) {
        stop()
        arm()
        guard sessionActive else { return }
        do {
            let p = try AVAudioPlayer(data: clip, fileTypeHint: AVFileType.wav.rawValue)
            p.delegate = self
            p.prepareToPlay()
            p.currentTime = min(max(0, offset), p.duration)
            guard p.play() else { return }
            player = p
        } catch {
            log.error("Clip failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Stops the clip right away. The session stays open for the next countdown.
    func stop() {
        player?.stop()
        player = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        Task { @MainActor in
            guard let current = self.player, ObjectIdentifier(current) == finished else { return }
            self.player = nil
        }
    }
}

/// The same clip as the web prototype: 660 Hz, 660 Hz, then a longer 990 Hz, one second apart.
enum CountdownClip {
    static func makeWAV() -> Data {
        let sampleRate = 44_100
        let count = Int(Double(sampleRate) * 3.2)
        let beeps: [(start: Double, freq: Double, length: Double)] = [(0, 660, 0.16), (1, 660, 0.16), (2, 990, 0.45)]

        var samples = [Int16](repeating: 0, count: count)
        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)
            var v = 0.0
            for b in beeps where t >= b.start && t < b.start + b.length {
                let k = t - b.start
                let envelope = min(1, k / 0.01, (b.start + b.length - t) / 0.04)
                v = sin(2 * .pi * b.freq * k) * envelope
            }
            samples[i] = Int16(max(-1, min(1, v * 0.8)) * 32_767)
        }

        let dataSize = UInt32(count * 2)
        var d = Data()
        func put<T: FixedWidthInteger>(_ value: T) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { d.append(contentsOf: $0) }
        }
        d.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36) + dataSize)
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(sampleRate)); put(UInt32(sampleRate * 2)); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(dataSize)
        for s in samples { put(s) }
        return d
    }
}
