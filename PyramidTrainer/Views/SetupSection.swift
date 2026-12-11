import SwiftUI

enum SetupField: Hashable { case rest, steps, reps(Int) }

struct SetupSection: View {
    @Environment(WorkoutController.self) private var controller
    @FocusState private var focus: SetupField?
    /// A setup change waiting for the user to confirm resetting the workout in progress.
    @State private var pending: PyramidSettings?

    var body: some View {
        let s = controller.settings
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                NumberField(title: "Rest per step (seconds)", value: s.restPerStep, range: PyramidSettings.restRange,
                            field: .rest, focus: $focus) { v in change { $0.restPerStep = v } }
                NumberField(title: "Step peak", value: s.steps, range: PyramidSettings.stepsRange,
                            field: .steps, focus: $focus) { v in change { $0.steps = v } }
            }
            ExerciseList(settings: s, focus: $focus, change: change)

            VStack(alignment: .leading, spacing: 4) {
                Text("Progression").font(.subheadline).foregroundStyle(Theme.mute)
                Menu {
                    Picker("Progression", selection: Binding(
                        get: { controller.settings.progression },
                        set: { p in change { $0.progression = p } }
                    )) {
                        ForEach(Progression.allCases) { Text($0.label).tag($0) }
                    }
                } label: {
                    MenuBox(text: s.progression.label)
                }
                .accessibilityLabel("Progression, \(s.progression.label)")
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focus = nil }
            }
        }
        .alert("Reset your current pyramid?",
               isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
               presenting: pending) { new in
            Button("Reset", role: .destructive) {
                controller.update(settings: new)
                pending = nil
            }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: { _ in
            Text("Changing the setup starts a new pyramid. The steps you've logged will be lost unless you save the workout first.")
        }
    }

    /// Applies a setup change right away, or asks first if it would wipe logged steps.
    private func change(_ edit: (inout PyramidSettings) -> Void) {
        var new = controller.settings
        edit(&new)
        new = new.clamped()
        guard new != controller.settings else { return }
        if controller.state.hasStarted && !new.sameWorkout(as: controller.settings) {
            pending = new
        } else {
            controller.update(settings: new)
        }
    }
}

/// Steps, reps, rest and a rough total time for the current setup, scoreboard style.
struct PlanTotals: View {
    let settings: PyramidSettings

    var body: some View {
        let t = PyramidPlan.totals(for: settings)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            stat("\(t.steps)", t.steps == 1 ? "step" : "steps")
            stat("\(t.reps)", t.reps == 1 ? "rep" : "reps")
            stat(Format.minutesSeconds(t.restSeconds), "rest")
            stat("≈\(PyramidPlan.estimatedMinutes(for: settings))", "min total")
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(Theme.number(30))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.mute)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A number box with − / + buttons. Typed values are applied when you leave the box.
struct NumberField: View {
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let field: SetupField
    var focus: FocusState<SetupField?>.Binding
    var showsTitle = true
    let onChange: (Int) -> Void

    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsTitle {
                Text(title).font(.subheadline).foregroundStyle(Theme.mute)
            }
            HStack(spacing: 6) {
                TextField(title, text: $text)
                    .keyboardType(.numberPad)
                    .focused(focus, equals: field)
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
                    .onSubmit(commit)
                Stepper(title, onIncrement: { apply(value + 1) }, onDecrement: { apply(value - 1) })
                    .labelsHidden()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { text = "\(value)" }
        .onChange(of: value) { _, v in text = "\(v)" }
        .onChange(of: focus.wrappedValue) { old, new in
            if old == field && new != field { commit() }
        }
    }

    private func commit() {
        guard let typed = Int(text.trimmingCharacters(in: .whitespaces)) else {
            text = "\(value)"
            return
        }
        apply(typed)
    }

    private func apply(_ v: Int) {
        let clamped = min(max(v, range.lowerBound), range.upperBound)
        if clamped != value { onChange(clamped) }
        // Show the current value. If the change went through, `value` updates and
        // the box follows; if it's waiting on the reset question, it keeps the old one.
        text = "\(value)"
    }
}

/// What each step is made of: one row per exercise with its reps per step.
/// Renaming an exercise never resets the pyramid; changing reps asks first.
struct ExerciseList: View {
    let settings: PyramidSettings
    var focus: FocusState<SetupField?>.Binding
    let change: ((inout PyramidSettings) -> Void) -> Void

    private let repsWidth: CGFloat = 150

    var body: some View {
        let list = settings.exercises
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(list.count > 1 ? "Exercises" : "Exercise").frame(maxWidth: .infinity, alignment: .leading)
                Text("Reps per step").frame(width: repsWidth, alignment: .leading)
                if list.count > 1 { Color.clear.frame(width: 24, height: 1) }
            }
            .font(.subheadline)
            .foregroundStyle(Theme.mute)
            .padding(.bottom, -4)

            ForEach(Array(list.enumerated()), id: \.offset) { i, entry in
                HStack(spacing: 10) {
                    exerciseMenu(i, entry.exercise)
                    NumberField(title: "Reps per step", value: entry.repsPerStep, range: PyramidSettings.repsRange,
                                field: .reps(i), focus: focus, showsTitle: false) { v in
                        change { $0.exercises[i].repsPerStep = v }
                    }
                    .frame(width: repsWidth)
                    if list.count > 1 {
                        Button {
                            change { $0.exercises.remove(at: i) }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Theme.mute)
                        }
                        .frame(width: 24)
                        .accessibilityLabel("Remove \(entry.exercise == .none ? "exercise \(i + 1)" : entry.exercise.label)")
                    }
                }
            }

            if list.count < PyramidSettings.maxExercises {
                Button {
                    change { $0.exercises.append(ExerciseEntry()) }
                } label: {
                    Label("Add exercise", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.red)
                }
                .padding(.top, 2)
            }
        }
    }

    private func exerciseMenu(_ i: Int, _ current: Exercise) -> some View {
        Menu {
            Picker("Exercise", selection: Binding(
                get: { current },
                set: { e in change { $0.exercises[i].exercise = e } }
            )) {
                ForEach(Exercise.allCases) { Text($0.label).tag($0) }
            }
        } label: {
            MenuBox(text: current.label, dimmed: current == .none)
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Exercise \(i + 1), \(current.label)")
    }
}

/// The boxed look of a dropdown: the current choice and an up-down chevron.
struct MenuBox: View {
    let text: String
    var dimmed = false

    var body: some View {
        HStack {
            Text(text)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(dimmed ? Theme.mute : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 46)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
    }
}
