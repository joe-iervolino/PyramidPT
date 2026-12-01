import Foundation
import HealthKit
import os

/// Runs each pyramid as an Apple Health workout session. While a session is
/// running, iOS keeps the app going with the phone locked, which is what lets
/// the 3-2-1 play on time and the lock screen move on. Finishing it saves a workout
/// to Apple Health; discarding it saves nothing.
@MainActor
final class HealthWorkout: NSObject, HKWorkoutSessionDelegate {
    private let log = Logger(category: "health")
    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var collectionEnded = false
    /// Operations run one after another so a quick Reset can't overtake a Start.
    private var queue: Task<Void, Never>?

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async {
        guard isAvailable else { return }
        do {
            try await store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [])
        } catch {
            log.error("Health permission request failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Starts a session if one isn't already running.
    func start(at date: Date) {
        enqueue { await self.startNow(at: date) }
    }

    /// Stops the session (pyramid complete) but keeps it ready to save.
    func end(at date: Date) {
        enqueue { await self.endNow(at: date) }
    }

    /// Ends the session and saves it to Apple Health (or throws it away if `save` is false).
    /// If no session is running (the app was closed since the pyramid started), the
    /// workout is written to Health directly from the start and end times instead.
    func finish(startDate: Date, endDate: Date, save: Bool) {
        enqueue {
            await self.endNow(at: endDate)
            guard let builder = self.builder else {
                if save { await self.saveDirectly(start: startDate, end: endDate) }
                return
            }
            if save {
                do {
                    _ = try await builder.finishWorkout()
                } catch {
                    self.log.error("Saving to Health failed: \(error.localizedDescription, privacy: .public)")
                    builder.discardWorkout()
                }
            } else {
                builder.discardWorkout()
            }
            self.clear()
        }
    }

    /// Ends the session without saving anything to Apple Health.
    func discard() {
        enqueue {
            self.session?.end()
            self.builder?.discardWorkout()
            self.clear()
        }
    }

    /// Ends the session right now, saving nothing. For when the app is being closed:
    /// otherwise iOS keeps showing the workout in the Dynamic Island.
    func endImmediately() {
        session?.end()
        builder?.discardWorkout()
        clear()
    }

    /// Writes a finished workout to Health without a live session.
    private func saveDirectly(start: Date, end: Date) async {
        guard isAvailable else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .functionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)
            try await builder.endCollection(at: max(end, start.addingTimeInterval(1)))
            _ = try await builder.finishWorkout()
        } catch {
            log.error("Saving to Health failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task { @MainActor in
            await previous?.value
            await operation()
        }
    }

    private func startNow(at date: Date) async {
        guard isAvailable, session == nil else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .functionalStrengthTraining
        config.locationType = .indoor
        do {
            let session = try HKWorkoutSession(healthStore: store, configuration: config)
            let builder = session.associatedWorkoutBuilder()
            session.delegate = self
            self.session = session
            self.builder = builder
            collectionEnded = false
            session.startActivity(with: date)
            try await builder.beginCollection(at: date)
        } catch {
            log.error("Workout session failed to start: \(error.localizedDescription, privacy: .public)")
            session?.end()
            builder?.discardWorkout()
            clear()
        }
    }

    private func endNow(at date: Date) async {
        guard let session, let builder, !collectionEnded else { return }
        collectionEnded = true
        session.end()
        do {
            try await builder.endCollection(at: date)
        } catch {
            log.error("Ending workout failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func clear() {
        session = nil
        builder = nil
        collectionEnded = false
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
                                    didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let message = error.localizedDescription
        let failed = ObjectIdentifier(workoutSession)
        Task { @MainActor in
            self.log.error("Workout session error: \(message, privacy: .public)")
            if let current = self.session, ObjectIdentifier(current) == failed {
                self.builder?.discardWorkout()
                self.clear()
            }
        }
    }
}
