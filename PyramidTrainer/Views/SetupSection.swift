import SwiftUI

enum SetupField: Hashable { case rest, steps, reps }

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
                NumberField(title: "Number of steps", value: s.steps, range: PyramidSettings.stepsRange,
                            field: .steps, focus: $focus) { v in change { $0.steps = v } }
            }
            HStack(alignment: .top, spacing: 12) {
                NumberField(title: "Reps per step", value: s.repsPerStep, range: PyramidSettings.repsRange,
                            field: .reps, focus: $focus) { v in change { $0.repsPerStep = v } }
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Progression").font(.subheadline).foregroundStyle(Theme.mute)
                Picker("Progression", selection: Binding(
                    get: { controller.settings.progression },
                    set: { p in change { $0.progression = p } }
                )) {
                    ForEach(Progression.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            PlanTotals(settings: s)
                .padding(.top, 8)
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
        if controller.state.hasStarted {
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
    let onChange: (Int) -> Void

    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline).foregroundStyle(Theme.mute)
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
