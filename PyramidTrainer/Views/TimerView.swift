import SwiftData
import SwiftUI
import UIKit

struct TimerView: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.modelContext) private var context
    @State private var showingPlan = false
    @State private var confirmReset = false

    var body: some View {
        let state = controller.state
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 0) {
                        // The hero shrinks on short screens (iPhone SE) so the button stays in view.
                        Hero(state: state, scale: min(1, geo.size.height / 700))
                            .padding(.top, 8)
                        PyramidDiagram(state: state)
                            .padding(.top, 28)
                        // Pushes the button and totals down to the tab bar when there's room.
                        Spacer(minLength: 28)
                        MainButton(state: state)
                        if let toast = controller.toast {
                            Text(toast)
                                .font(.footnote)
                                .foregroundStyle(Theme.blue)
                                .multilineTextAlignment(.center)
                                .padding(.top, 10)
                        }
                        // Plan estimates only matter before and during the pyramid;
                        // once it's complete the hero and session log are the summary.
                        if state.phase != .done {
                            PlanTotals(settings: controller.settings)
                                .padding(.top, 14)
                        }
                        if state.hasStarted {
                            SessionLog()
                                .padding(.top, 28)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .frame(minHeight: geo.size.height)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Theme.bg)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    let on = controller.preferences.soundOn
                    Button {
                        var p = controller.preferences
                        p.soundOn.toggle()
                        controller.update(preferences: p)
                    } label: {
                        Image(systemName: on ? "speaker.wave.2" : "speaker.slash")
                    }
                    .tint(Theme.ink)
                    .accessibilityLabel("Sound")
                    .accessibilityValue(on ? "On" : "Off")
                }
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.headline)
                        .lineLimit(1)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingPlan = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Edit plan")
                    .tint(Theme.ink)
                    Menu {
                        Button("Save workout", systemImage: "square.and.arrow.down") {
                            controller.saveWorkout(in: context)
                        }
                        .disabled(!state.hasStarted || controller.isSaved)
                        Button("Reset pyramid", systemImage: "arrow.counterclockwise", role: .destructive) {
                            // Nothing to lose once it's saved, so no need to ask.
                            if controller.isSaved { controller.reset() } else { confirmReset = true }
                        }
                        .disabled(!state.hasStarted)
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("More")
                    .tint(Theme.ink)
                    // Anchored to the menu button so the popover points at it.
                    .confirmationDialog("Reset this pyramid?", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("Reset pyramid", role: .destructive) { controller.reset() }
                    } message: {
                        Text("The steps you've logged will be lost unless you save the workout first.")
                    }
                }
            }
            .sheet(isPresented: $showingPlan) {
                PlanSheet()
            }
        }
        // Keep the screen on while the timer is in front.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// "Pull-ups + Burpees", or the plan when no exercise is named.
    private var title: String {
        let named = controller.settings.exercises.map(\.exercise).filter { $0 != .none }
        return named.isEmpty ? "Pyramid" : named.map(\.label).joined(separator: " + ")
    }
}

// MARK: - Hero: the rep count while lifting, a ring while resting

struct Hero: View {
    let state: WorkoutState
    /// 1 on a tall phone, smaller on short screens.
    var scale: CGFloat = 1

    var body: some View {
        VStack(spacing: 0) {
            phaseLine
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.mute)

            TimelineView(.periodic(from: .now, by: 0.1)) { timeline in
                let now = timeline.date
                Group {
                    switch state.phase {
                    case .rest: restRing(now)
                    case .work: workCount
                    case .done: doneCount
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var phaseLine: Text {
        switch state.phase {
        case .done:
            Text("Pyramid \(Text("complete").foregroundStyle(Theme.ink))")
        case .rest:
            Text("Rest after step \(Text("\(state.index + 1)").foregroundStyle(Theme.ink)) of \(state.totalSteps)")
        case .work:
            Text("Step \(Text("\(state.index + 1)").foregroundStyle(Theme.ink)) of \(state.totalSteps)")
        }
    }

    private func bigNumber(_ text: String, color: Color) -> some View {
        Text(text)
            .font(Theme.number(184 * scale))
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .foregroundStyle(color)
            .contentTransition(.numericText())
            // The font's line box is much taller than its digits; tighten it.
            .padding(.vertical, -22 * scale)
    }

    @ViewBuilder private var workCount: some View {
        if let step = state.current {
            VStack(spacing: 0) {
                bigNumber("\(step.reps)", color: Theme.red)
                Text(step.reps == 1 ? "rep" : "reps")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.mute)
                    .padding(.top, -4)
                let named = state.settings.exercises.contains { $0.exercise != .none }
                if named {
                    let chips = ForEach(Array(state.settings.breakdown(level: step.level).enumerated()), id: \.offset) { _, item in
                        Text("\(Text("\(item.reps)").foregroundStyle(Theme.red).fontWeight(.semibold)) \(chipName(item.exercise, item.reps))")
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Theme.card, in: Capsule())
                    }
                    // In a row when they fit, stacked at large text sizes.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { chips.lineLimit(1) }
                        VStack(spacing: 8) { chips }
                    }
                    .padding(.top, 18)
                }
                Text(restAfter(step))
                    .font(.body)
                    .foregroundStyle(Theme.mute)
                    .padding(.top, 12)
            }
        }
    }

    private var doneCount: some View {
        VStack(spacing: 0) {
            bigNumber("\(state.totalReps)", color: Theme.ink)
            Text("total reps")
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.mute)
                .padding(.top, -4)
        }
    }

    private func restRing(_ now: Date) -> some View {
        let remaining = state.remaining(at: now)
        let total = state.current.map { Double($0.rest) } ?? 0
        return VStack(spacing: 0) {
            ZStack {
                Circle().stroke(Theme.empty, lineWidth: 14)
                Circle()
                    .trim(from: 0, to: max(0, 1 - state.restProgress(at: now)))
                    .stroke(Theme.blue, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(Format.minutesSeconds(Int(remaining.rounded(.up))))
                        .font(Theme.number(100 * scale))
                        .foregroundStyle(Theme.blue)
                        .contentTransition(.numericText(countsDown: true))
                    if total > 0 {
                        Text("of \(Format.minutesSeconds(Int(total))) rest")
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.mute)
                    }
                }
            }
            .frame(width: 240 * scale, height: 240 * scale)
            .padding(.top, 12)
            Group {
                if let next = state.next {
                    Text("Next: \(Text(state.settings.describe(level: next.level) ?? Format.reps(next.reps)).foregroundStyle(Theme.ink).fontWeight(.semibold))")
                } else {
                    Text("Last rest")
                }
            }
            .font(.body)
            .foregroundStyle(Theme.mute)
            .multilineTextAlignment(.center)
            .padding(.top, 18)
        }
    }

    /// "Pull-up" or "Pull-ups": the exercise word from `count`, capitalised.
    private func chipName(_ exercise: Exercise, _ reps: Int) -> String {
        let word = exercise.count(reps).drop { $0 != " " }.dropFirst()
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    private func restAfter(_ step: PyramidStep) -> String {
        if step.rest == 0 { return "last step" }
        return step.rest >= 60 ? "\(Format.clock(Double(step.rest))) rest after" : "\(step.rest) s rest after"
    }
}

// MARK: - Main button

struct MainButton: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.modelContext) private var context
    let state: WorkoutState

    var body: some View {
        Button {
            switch state.phase {
            case .work: controller.completeStep()
            case .rest: controller.skipRest()
            case .done:
                if controller.isSaved { controller.reset() } else { controller.saveWorkout(in: context) }
            }
        } label: {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(background, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }

    private var background: Color {
        switch state.phase {
        case .work: Theme.red
        case .rest: Theme.blue.opacity(0.15)
        // Red is reps, blue is rest, ink is complete; once saved it steps back to grey.
        case .done: controller.isSaved ? Theme.empty : Theme.ink
        }
    }

    private var foreground: Color {
        switch state.phase {
        case .work: .white
        case .rest: Theme.blue
        // Ink flips to white in dark mode, so the text flips the other way.
        case .done: controller.isSaved ? Theme.ink : Color(uiColor: .systemBackground)
        }
    }

    private var title: String {
        switch state.phase {
        case .work: "Complete step"
        case .rest: "Skip rest"
        case .done: controller.isSaved ? "Reset pyramid" : "Save workout"
        }
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A rounded secondary button, used on the Garmin import sheet.
struct CardButtonStyle: ButtonStyle {
    var filled = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.8)
            .foregroundStyle(filled ? Theme.bg : Theme.ink)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(filled ? Theme.ink : Theme.card, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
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
        let plate = min(16, (150 - CGFloat(maxLevel - 1) * gap) / CGFloat(maxLevel))
        // As tall as the tallest column, at most 150 pt.
        let height = CGFloat(maxLevel) * plate + CGFloat(maxLevel - 1) * gap

        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(plan.indices, id: \.self) { i in
                    let look = look(i)
                    column(level: plan[i].level, plate: plate, gap: gap, color: color(look))
                        .modifier(Pulse(active: look == .current && !reduceMotion))
                        .frame(maxWidth: 56)
                }
            }
            .frame(height: height, alignment: .bottom)

            if plan.count <= 13 {
                HStack(spacing: spacing) {
                    ForEach(plan.indices, id: \.self) { i in
                        Text("\(plan[i].reps)")
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .foregroundStyle(look(i) == .current ? Theme.red : Theme.mute)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: 56)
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
                RoundedRectangle(cornerRadius: min(5, plate / 3))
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
        VStack(alignment: .leading, spacing: 7) {
            Text("This session")
                .font(.footnote)
                .textCase(.uppercase)
                .foregroundStyle(Theme.mute)
                .padding(.leading, 16)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(log.reversed().enumerated()), id: \.element.id) { i, entry in
                    let step = Text("Step \(entry.number) · \(Format.reps(entry.reps))")
                    let time = Text(entry.at, format: .dateTime.hour().minute().second())
                        .foregroundStyle(Theme.mute)
                    // Side by side when it fits, stacked at large text sizes.
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            step.lineLimit(1)
                            Spacer()
                            time.lineLimit(1)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            step
                            time
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                    }
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
                    .padding(.trailing, 16)
                    .overlay(alignment: .bottom) {
                        if i < log.count - 1 { Rectangle().fill(Theme.line).frame(height: 0.5) }
                    }
                    .padding(.leading, 16)
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 26))
        }
    }
}
