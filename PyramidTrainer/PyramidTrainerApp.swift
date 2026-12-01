import SwiftData
import SwiftUI

@main
struct PyramidTrainerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var controller = WorkoutController.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(controller)
        }
        .modelContainer(Persistence.container)
    }
}

struct RootView: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Timer", systemImage: "timer") {
                TimerView()
            }
            Tab("Saved workouts", systemImage: "list.bullet.rectangle") {
                SavedWorkoutsView()
            }
        }
        .tint(Theme.red)
        .task {
            await controller.health.requestAuthorization()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                controller.sceneDidBecomeActive()
            }
        }
    }
}
