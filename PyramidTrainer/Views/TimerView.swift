import SwiftData
import SwiftUI
import UIKit

struct TimerView: View {
    @Environment(WorkoutController.self) private var controller

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScoreboardCard()
                    PlanTotals(settings: controller.settings)
                        .padding(.top, 12)
                    SectionTitle("Setup")
                    SetupSection()
                    SectionTitle("This session")
                    SessionLog()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle("Pyramid rest timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    let on = controller.preferences.soundOn
                    Button {
                        var p = controller.preferences
                        p.soundOn.toggle()
                        controller.update(preferences: p)
                    } label: {
                        Image(systemName: on ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .foregroundStyle(on ? Theme.ink : Theme.mute)
                    }
                    .accessibilityLabel("Sound")
                    .accessibilityValue(on ? "On" : "Off")
                }
            }
        }
        // Keep the screen on while the timer is in front.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Theme.heading(22))
            .foregroundStyle(Theme.ink)
            .padding(.top, 26)
            .padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Scoreboard

struct ScoreboardCard: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.modelContext) private var context

    var body: some View {
        let state = controller.state
        VStack(spacing: 0) {
            phaseLine(state)
                .font(.system(size: 18, weight: .semibold).width(.condensed))
                .foregroundStyle(Theme.mute)

            TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
                let now = timeline.date
                VStack(spacing: 0) {
                    Text(bigValue(state, now))
                        .font(Theme.number(120))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .foregroundStyle(state.isResting ? Theme.blue : Theme.red)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                        .contentTransition(.numericText(countsDown: true))
                    Text(subtitle(state))
                        .foregroundStyle(Theme.mute)
                        .frame(minHeight: 22)
                    ProgressBar(value: state.restProgress(at: now))
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                }
                .accessibilityElement(children: .combine)
            }

            MainButton(state: state)

            PyramidDiagram(state: state)
                .padding(.top, 22)

            // Kept well away from Complete step so they're hard to hit by mistake.
            HStack(spacing: 10) {
                Button("Save workout") { controller.saveWorkout(in: context) }
                    .buttonStyle(CardButtonStyle(filled: state.isDone))  // stands out once the pyramid is complete
                    .disabled(!state.hasStarted)
                Button("Reset pyramid") { controller.reset() }
                    .buttonStyle(CardButtonStyle())
            }
            .padding(.top, 22)

            if let toast = controller.toast {
                Text(toast)
                    .font(.footnote)
                    .foregroundStyle(Theme.blue)
                    .padding(.top, 10)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.line))
    }

    private func phaseLine(_ s: WorkoutState) -> Text {
        switch s.phase {
        case .done:
            Text("Pyramid \(Text("complete").foregroundStyle(Theme.ink).bold())")
        case .rest:
            Text("Rest after step \(Text("\(s.index + 1)").foregroundStyle(Theme.ink).bold()) of \(s.totalSteps)")
        case .work:
            Text("Step \(Text("\(s.index + 1)").foregroundStyle(Theme.ink).bold()) of \(s.totalSteps)")
        }
    }

    private func bigValue(_ s: WorkoutState, _ now: Date) -> String {
        switch s.phase {
        case .done: "\(s.totalReps)"
        case .rest: Format.clock(s.remaining(at: now))
        case .work: "\(s.current?.reps ?? 0)"
        }
    }

    private func subtitle(_ s: WorkoutState) -> String {
        switch s.phase {
        case .done:
            return "total reps — save it below"
        case .rest:
            return s.next.map { "next: \(s.settings.describe(level: $0.level) ?? Format.reps($0.reps))" } ?? "last rest"
        case .work:
            guard let step = s.current else { return "" }
            let word = step.reps == 1 ? "rep" : "reps"
            let after = step.rest == 0 ? "last step"
                : step.rest >= 60 ? "\(Format.clock(Double(step.rest))) rest after"
                : "\(step.rest)s rest after"
            if let detail = s.settings.describe(level: step.level) { return "\(detail) · \(after)" }
            return "\(word) — tap when done · \(after)"
        }
    }
}

struct MainButton: View {
    @Environment(WorkoutController.self) private var controller
    let state: WorkoutState

    var body: some View {
        Button {
            switch state.phase {
            case .work: controller.completeStep()
            case .rest: controller.skipRest()
            case .done: break
            }
        } label: {
            Text(title)
                .font(Theme.heading(28))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 76)
                .background(state.isResting ? Theme.blue : Theme.red, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(state.isDone)
        .opacity(state.isDone ? 0.45 : 1)
    }

    private var title: String {
        switch state.phase {
        case .work: "Complete step"
        case .rest: "Skip rest"
        case .done: "Done"
        }
    }
}

struct CardButtonStyle: ButtonStyle {
    var filled = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.8)
            .foregroundStyle(filled ? Theme.bg : Theme.ink)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(filled ? Theme.ink : Theme.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(filled ? Theme.ink : Theme.line))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
    }
}

struct ProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.empty)
                Capsule().fill(Theme.blue)
                    .frame(width: geo.size.width * min(1, max(0, value)))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

// MARK: - Pyramid of plates

struct PyramidDiagram: View {
    let state: WorkoutState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Look { case todo, done, current, next }

    var body: some View {
        let plan = state.plan
        let maxLevel = max(1, state.settings.steps)
        let spacing: CGFloat = plan.count > 15 ? 2 : 6
        let gap: CGFloat = maxLevel > 10 ? 2 : 3
        let plate = min(12, (150 - CGFloat(maxLevel - 1) * gap) / CGFloat(maxLevel))
        // As tall as the tallest column, at most 150 pt.
        let height = CGFloat(maxLevel) * plate + CGFloat(maxLevel - 1) * gap

        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(plan.indices, id: \.self) { i in
                    let look = look(i)
                    column(level: plan[i].level, plate: plate, gap: gap, color: color(look))
                        .modifier(Pulse(active: look == .current && !reduceMotion))
                        .frame(maxWidth: 46)
                }
            }
            .frame(height: height, alignment: .bottom)

            if plan.count <= 13 {
                HStack(spacing: spacing) {
                    ForEach(plan.indices, id: \.self) { i in
                        Text("\(plan[i].reps)")
                            .font(.system(size: 13, weight: .semibold).width(.condensed))
                            .foregroundStyle(look(i) == .current ? Theme.red : Theme.mute)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: 46)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func column(level: Int, plate: CGFloat, gap: CGFloat, color: Color) -> some View {
        VStack(spacing: gap) {
            ForEach(0..<level, id: \.self) { _ in
                RoundedRectangle(cornerRadius: min(3, plate / 2))
                    .fill(color)
                    .frame(height: plate)
            }
        }
    }

    private func look(_ i: Int) -> Look {
        if state.isResting && i == state.index + 1 { return .next }
        if i < state.index || state.isDone || (i == state.index && state.isResting) { return .done }
        if i == state.index { return .current }
        return .todo
    }

    private func color(_ look: Look) -> Color {
        switch look {
        case .todo: Theme.empty
        case .done: Theme.ink
        case .current: Theme.red
        case .next: Theme.blue
        }
    }
}

private struct Pulse: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([1.0, 0.55]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in .easeInOut(duration: 0.6) }
        } else {
            content
        }
    }
}

// MARK: - Session log

struct SessionLog: View {
    @Environment(WorkoutController.self) private var controller

    var body: some View {
        let log = controller.state.log
        VStack(spacing: 0) {
            if log.isEmpty {
                Text("Nothing logged yet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.mute)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(log.reversed()) { entry in
                    HStack {
                        Text("Step \(entry.number) · \(Format.reps(entry.reps))")
                        Spacer()
                        Text(entry.at, format: .dateTime.hour().minute().second())
                    }
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 2)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
                }
            }
        }
    }
}
