import SwiftUI

enum SetupField: Hashable { case rest, steps, reps(Int) }

/// The plan editor, shown as a sheet from the timer. Changes apply right away;
/// one that would wipe logged steps asks first.
struct PlanSheet: View {
    @Environment(WorkoutController.self) private var controller
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: SetupField?
    /// A setup change waiting for the user to confirm resetting the workout in progress.
    @State private var pending: PyramidSettings?

    var body: some View {
        let s = controller.settings
        NavigationStack {
            Form {
                Section {
                    PlanPreview(settings: s)
                }
                Section {
                    Picker("Progression", selection: Binding(
                        get: { controller.settings.progression },
                        set: { p in change { $0.progression = p } }
                    )) {
                        ForEach(Progression.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.mute)
                    NumberField(title: "Peak step", value: s.steps, range: PyramidSettings.stepsRange,
                                field: .steps, focus: $focus) { v in change { $0.steps = v } }
                    NumberField(title: "Rest per step", unit: "s", value: s.restPerStep, range: PyramidSettings.restRange,
                                field: .rest, focus: $focus) { v in change { $0.restPerStep = v } }
                } header: {
                    FormHeader("Pyramid")
                }
                ExerciseList(settings: s, focus: $focus, change: change)
            }
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Changes apply as you make them, so both buttons just close the sheet.
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") {
                        focus = nil
                        dismiss()
                    }
                    .tint(Theme.ink)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") {
                        focus = nil
                        dismiss()
                    }
                }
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
                Text("Changing the plan starts a new pyramid. The steps you've logged will be lost unless you save the workout first.")
            }
        }
        .tint(Theme.red)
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

/// A small uppercase section header, like Settings.
struct FormHeader: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote)
            .textCase(.uppercase)
            .foregroundStyle(Theme.mute)
    }
}

/// A small picture of the pyramid with its totals, at the top of the plan sheet.
struct PlanPreview: View {
    let settings: PyramidSettings
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let t = PyramidPlan.totals(for: settings)
        let levels = PyramidPlan.steps(for: settings).map(\.level)
        let peak = max(1, levels.max() ?? 1)
        let plate = min(9, (48 - CGFloat(peak - 1) * 2) / CGFloat(peak))
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            HStack(alignment: .bottom, spacing: levels.count > 15 ? 1 : 4) {
                ForEach(levels.indices, id: \.self) { i in
                    VStack(spacing: 2) {
                        ForEach(0..<levels[i], id: \.self) { _ in
                            RoundedRectangle(cornerRadius: min(3, plate / 3)).fill(Theme.red).frame(height: plate)
                        }
                    }
                    .frame(maxWidth: 24)
                }
            }
            .frame(width: 96, height: 48, alignment: .bottomLeading)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(t.steps) \(t.steps == 1 ? "step" : "steps") · \(Format.reps(t.reps))")
                    .font(.headline)
                Text("\(Format.minutesSeconds(t.restSeconds)) of rest · about \(PyramidPlan.estimatedMinutes(for: settings)) min")
                    .font(.subheadline)
                    .foregroundStyle(Theme.mute)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// Steps, reps, rest and a rough total time for the current setup, scoreboard style.
struct PlanTotals: View {
    let settings: PyramidSettings
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let t = PyramidPlan.totals(for: settings)
        let stats = [
            ("\(t.steps)", t.steps == 1 ? "step" : "steps"),
            ("\(t.reps)", t.reps == 1 ? "rep" : "reps"),
            (Format.minutesSeconds(t.restSeconds), "rest"),
            ("~\(PyramidPlan.estimatedMinutes(for: settings))", "min total"),
        ]
        Group {
            if typeSize.isAccessibilitySize {
                // Too big for four across: one stat per line.
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(stats, id: \.1) { value, label in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(value).font(.title2.bold().monospacedDigit()).foregroundStyle(Theme.ink)
                            Text(label).font(.footnote).foregroundStyle(Theme.mute)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
            } else {
                HStack(spacing: 0) {
                    ForEach(stats, id: \.1) { value, label in stat(value, label) }
                }
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.mute)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A list row: title, a value you can type into, and − / + buttons.
/// Typed values are applied when you leave the box.
struct NumberField: View {
    let title: String
    var unit: String? = nil
    let value: Int
    let range: ClosedRange<Int>
    let field: SetupField
    var focus: FocusState<SetupField?>.Binding
    var showsTitle = true
    let onChange: (Int) -> Void

    @State private var text = ""
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Room for three digits at any text size.
    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 44

    var body: some View {
        // At accessibility text sizes the title goes above the value and stepper.
        let stacked = showsTitle && typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            if showsTitle {
                Text(title)
                if !stacked { Spacer(minLength: 8) }
            }
            HStack(spacing: 10) {
                valueAndStepper
            }
        }
        .onAppear { text = "\(value)" }
        .onChange(of: value) { _, v in text = "\(v)" }
        .onChange(of: focus.wrappedValue) { old, new in
            if old == field && new != field { commit() }
        }
    }

    @ViewBuilder private var valueAndStepper: some View {
            HStack(spacing: 3) {
                TextField(title, text: $text)
                    .keyboardType(.numberPad)
                    .focused(focus, equals: field)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: fieldWidth)
                    .onSubmit(commit)
                if let unit { Text(unit).fixedSize() }
            }
            .foregroundStyle(Theme.mute)
            .layoutPriority(1)
            Stepper(title, onIncrement: { apply(value + 1) }, onDecrement: { apply(value - 1) })
                .labelsHidden()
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let list = settings.exercises
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        Section {
            ForEach(Array(list.enumerated()), id: \.offset) { i, entry in
                layout {
                    exerciseMenu(i, entry.exercise)
                    if !stacked { Spacer(minLength: 8) }
                    NumberField(title: "Reps per step", value: entry.repsPerStep, range: PyramidSettings.repsRange,
                                field: .reps(i), focus: focus, showsTitle: false) { v in
                        change { $0.exercises[i].repsPerStep = v }
                    }
                }
                .deleteDisabled(list.count < 2)
            }
            .onDelete { offsets in
                change { s in offsets.sorted(by: >).forEach { s.exercises.remove(at: $0) } }
            }

            if list.count < PyramidSettings.maxExercises {
                Button {
                    change { $0.exercises.append(ExerciseEntry()) }
                } label: {
                    Label("Add exercise", systemImage: "plus")
                }
            }
        } header: {
            FormHeader(list.count > 1 ? "Exercises · reps per step" : "Exercise · reps per step")
        } footer: {
            Text("Each step multiplies these by its level, so step 2 is \(settings.describe(level: 2) ?? "twice the reps of step 1").")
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
            HStack(spacing: 4) {
                Text(current.label)
                    .foregroundStyle(current == .none ? Theme.mute : Theme.ink)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.mute)
            }
        }
        .accessibilityLabel("Exercise \(i + 1), \(current.label)")
    }
}
