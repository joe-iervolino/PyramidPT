import Foundation
import Observation
import SwiftData

/// The one place the workout is driven from: the screen, the lock screen buttons
/// and the background timers all go through here.
@MainActor
@Observable
final class WorkoutController {
    static let shared = WorkoutController()

    private(set) var state: WorkoutState
    private(set) var preferences: Preferences
    private(set) var toast: String?
    /// Start time of the finished pyramid that was last saved, so a saved pyramid
    /// stays on screen (with Reset in place of Save) even after a relaunch.
    private var savedWorkoutStart: Date?

    @ObservationIgnored let health = HealthWorkout()
    @ObservationIgnored private let audio = CountdownAudio()
    @ObservationIgnored private let liveActivity = LiveActivityManager()
    @ObservationIgnored private var restTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    /// Rest end time the 3-2-1 has already been played for, so it never plays twice.
    @ObservationIgnored private var countdownPlayedFor: Date?

    private init() {
        let settings = Store.load(PyramidSettings.self, .settings)?.clamped() ?? PyramidSettings()
        preferences = Store.load(Preferences.self, .preferences) ?? Preferences()
        savedWorkoutStart = Store.load(Date.self, .savedWorkoutStart)
        // Pick up a workout that was in progress when the app was closed.
        if let saved = Store.load(WorkoutState.self, .workout), saved.settings == settings {
            state = saved
        } else {
            state = WorkoutState(settings: settings)
        }
        if state.advance(to: Date()) {
            Store.save(state, .workout)
        }
        scheduleRestTimers()
    }

    var settings: PyramidSettings { state.settings }

    /// The pyramid is complete and already in History.
    var isSaved: Bool {
        state.isDone && savedWorkoutStart != nil && savedWorkoutStart == state.startedAt
    }

    // MARK: - Actions

    func completeStep() {
        let now = Date()
        catchUp(now)
        guard state.completeStep(at: now) else { return }
        if state.log.count == 1 {
            health.start(at: now)
        }
        Haptics.tap()
        stateChanged()
    }

    func skipRest() {
        let now = Date()
        // The rest may already be over (app was asleep): just move on, don't skip a step.
        if catchUp(now) { return }
        guard state.skipRest(at: now) else { return }
        audio.stop()
        stateChanged()
    }

    func reset() {
        audio.disarm()
        health.discard()
        state = WorkoutState(settings: state.settings)
        stateChanged()
    }

    /// Changing a setting resets the pyramid, except renaming exercises, which
    /// doesn't change the steps, reps or rest.
    func update(settings new: PyramidSettings) {
        let clamped = new.clamped()
        guard clamped != state.settings else { return }
        Store.save(clamped, .settings)
        if clamped.sameWorkout(as: state.settings) {
            state.settings = clamped
            stateChanged()
            return
        }
        audio.disarm()
        health.discard()
        state = WorkoutState(settings: clamped)
        stateChanged()
    }

    func update(preferences new: Preferences) {
        preferences = new
        Store.save(new, .preferences)
        syncAudio()
    }

    /// Saves the workout to History (and Apple Health). A finished pyramid stays on
    /// screen so the summary can still be seen; one saved part-way through is reset.
    @discardableResult
    func saveWorkout(in context: ModelContext) -> Bool {
        guard state.hasStarted, !isSaved else { return false }
        let now = Date()
        catchUp(now)
        let record = WorkoutRecord(state: state, savedAt: now)
        context.insert(record)
        do {
            try context.save()
        } catch {
            context.delete(record)
            showToast("Could not save. Try again.")
            return false
        }
        audio.disarm()
        health.finish(startDate: state.startedAt ?? now, endDate: state.finishedAt ?? now,
                      save: preferences.saveToHealth)
        if state.isDone {
            savedWorkoutStart = state.startedAt
            Store.save(savedWorkoutStart, .savedWorkoutStart)
            Haptics.tap()
            showToast("Saved to History")
        } else {
            state = WorkoutState(settings: state.settings)
            stateChanged()
            showToast("Saved. Find it in History.")
        }
        return true
    }

    /// Called whenever the app comes to the front.
    func sceneDidBecomeActive() {
        if !catchUp(Date()) {
            scheduleRestTimers()
            liveActivity.sync(state)
        }
        syncAudio()
        if state.isInProgress {
            // Restarts the background session if the app was closed mid-workout.
            // Does nothing if it's already running.
            health.start(at: state.startedAt ?? Date())
        }
    }

    /// The app is being force quit. Stop the workout session and audio; the pyramid
    /// itself stays saved, so reopening the app picks it up and starts a new session.
    func appWillTerminate() {
        audio.disarm()
        health.endImmediately()
    }

    // MARK: - Internals

    /// Moves past a rest that has already run out. Returns true if it did.
    @discardableResult
    private func catchUp(_ now: Date) -> Bool {
        guard state.advance(to: now) else { return false }
        stateChanged()
        return true
    }

    private func stateChanged() {
        Store.save(state, .workout)
        syncAudio()
        scheduleRestTimers()
        liveActivity.sync(state)
        if state.isDone {
            health.end(at: state.finishedAt ?? Date())
        }
    }

    /// Keeps the audio session open for the whole workout (see CountdownAudio),
    /// and closed otherwise. Opening only works while the app is on screen,
    /// which is where the first Complete step tap happens.
    private func syncAudio() {
        if state.isInProgress && preferences.soundOn {
            audio.arm()
        } else {
            audio.disarm()
        }
    }

    /// Sleeps until 3 s before the rest ends (plays the 3-2-1), then until the end.
    /// Times always come from the stored end date, so a late wake-up can't drift.
    private func scheduleRestTimers() {
        restTask?.cancel()
        restTask = nil
        guard let end = state.restEnd else { return }
        restTask = Task { [weak self] in
            let countdownAt = Countdown.startTime(forRestEnding: end)
            while countdownAt.timeIntervalSinceNow > 0 {
                try? await Task.sleep(for: .seconds(countdownAt.timeIntervalSinceNow), tolerance: .milliseconds(5))
                if Task.isCancelled { return }
            }
            self?.playCountdown(restEnd: end)
            while end.timeIntervalSinceNow > 0 {
                try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow), tolerance: .milliseconds(5))
                if Task.isCancelled { return }
            }
            self?.restTimeUp()
        }
    }

    private func playCountdown(restEnd end: Date) {
        guard preferences.soundOn, countdownPlayedFor != end, state.restEnd == end,
              let offset = Countdown.clipOffset(remaining: end.timeIntervalSinceNow) else { return }
        countdownPlayedFor = end
        audio.play(from: offset)
    }

    private func restTimeUp() {
        if catchUp(Date()) {
            Haptics.restOver()
        }
    }

    private func showToast(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if Task.isCancelled { return }
            self?.toast = nil
        }
    }
}
