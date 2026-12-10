import SwiftData
import SwiftUI

struct SavedWorkoutsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutRecord.date, order: .reverse) private var records: [WorkoutRecord]
    @State private var editing: WorkoutRecord?
    @State private var armed: PersistentIdentifier?
    @State private var disarmTask: Task<Void, Never>?
    @State private var errorText: String?
    @State private var sharing: SharedFile?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 16) {
                        summary(records.count, records.count == 1 ? "workout" : "workouts")
                        summary(records.reduce(0) { $0 + $1.reps }, "total reps")
                    }
                    if records.isEmpty {
                        Text("No saved workouts yet. Finish some steps and tap Save workout.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.mute)
                    }
                    ForEach(records) { record in
                        card(record)
                    }
                    if let errorText {
                        Text(errorText).font(.footnote).foregroundStyle(Theme.red)
                    }
                    HealthSetting()
                        .padding(.top, 12)
                    Text("To add a workout to Garmin Connect, tap Garmin on it. Pyramid PT saves it as a file and opens Garmin's import page.")
                        .font(.footnote)
                        .foregroundStyle(Theme.mute)
                    Text(Persistence.isTemporary
                         ? "Saved workouts couldn't be opened, so workouts saved now will be lost when the app closes."
                         : "Saved on this iPhone only.")
                        .font(.footnote)
                        .foregroundStyle(Persistence.isTemporary ? Theme.red : Theme.mute)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .background(Theme.bg)
            .navigationTitle("Saved workouts")
            .sheet(item: $sharing) { file in
                GarminImportSheet(fileURL: file.url)
            }
            .sheet(item: $editing) { record in
                EditWorkoutView(record: record)
            }
        }
    }

    private func summary(_ n: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(n)").font(Theme.number(26)).foregroundStyle(Theme.ink)
            Text(label).foregroundStyle(Theme.mute)
        }
        .accessibilityElement(children: .combine)
    }

    private func card(_ w: WorkoutRecord) -> some View {
        let isArmed = armed == w.persistentModelID
        return VStack(alignment: .leading, spacing: 4) {
            Text(w.name)
                .font(Theme.heading(22))
                .foregroundStyle(Theme.ink)
            let named = w.exercises.filter { $0.exercise != .none }
            if !named.isEmpty {
                Text(named.map(\.exercise.label).joined(separator: " + "))
                    .font(.headline)
                    .foregroundStyle(Theme.red)
            }
            Text(w.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().year().hour().minute())
                .font(.subheadline)
                .foregroundStyle(Theme.mute)
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                stat("\(w.reps)", w.reps == 1 ? "rep" : "reps")
                stat("\(w.stepsDone)/\(w.stepsTotal)", "steps")
                stat(Format.duration(w.durationSec), "")
            }
            .padding(.vertical, 6)
            Text(w.plan.map(String.init).joined(separator: " · ") + " · \(w.restPerStep)s rest per step")
                .font(.subheadline)
                .foregroundStyle(Theme.mute)
            if w.exercises.count > 1 {
                Text(w.repsByExercise.map { $0.exercise.count($0.reps) }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(Theme.mute)
            }
            if !w.note.isEmpty {
                Text(w.note)
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 4)
            }
            HStack(spacing: 10) {
                Button("Edit") {
                    armed = nil
                    editing = w
                }
                .buttonStyle(CardButtonStyle())
                Button {
                    shareToGarmin(w)
                } label: {
                    Label("Garmin", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(CardButtonStyle())
                .accessibilityLabel("Export to Garmin")
                Button(isArmed ? "Tap again to delete" : "Delete") {
                    delete(w)
                }
                .buttonStyle(DeleteButtonStyle(armed: isArmed))
            }
            .padding(.top, 8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(Theme.number(22)).foregroundStyle(Theme.ink)
            if !label.isEmpty { Text(label).foregroundStyle(Theme.mute) }
        }
        .accessibilityElement(children: .combine)
    }

    /// Saves the workout as a Garmin .FIT file and shows how to import it.
    private func shareToGarmin(_ w: WorkoutRecord) {
        do {
            sharing = SharedFile(url: try GarminExport.writeFile(for: w))
            errorText = nil
        } catch {
            errorText = "Could not create the Garmin file. Try again."
        }
    }

    /// First tap arms the button for 3 seconds; a second tap deletes. No pop-up.
    private func delete(_ w: WorkoutRecord) {
        let id = w.persistentModelID
        guard armed == id else {
            armed = id
            disarmTask?.cancel()
            disarmTask = Task {
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { armed = nil }
            }
            return
        }
        armed = nil
        disarmTask?.cancel()
        context.delete(w)
        do {
            try context.save()
            errorText = nil
        } catch {
            context.rollback()
            errorText = "Could not delete. Try again."
        }
    }
}

struct DeleteButtonStyle: ButtonStyle {
    let armed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(armed ? .white : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(armed ? Theme.red : Theme.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(armed ? Theme.red : Theme.line))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct EditWorkoutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let record: WorkoutRecord

    @State private var name = ""
    @State private var date = Date()
    @State private var reps = ""
    @State private var note = ""
    @State private var exercises: [ExerciseEntry] = []
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    DatePicker("Date and time", selection: $date)
                    ForEach(exercises.indices, id: \.self) { i in
                        Picker(exercises.count > 1 ? "Exercise \(i + 1)" : "Exercise", selection: $exercises[i].exercise) {
                            ForEach(Exercise.allCases) { Text($0.label).tag($0) }
                        }
                    }
                    LabeledContent("Total reps") {
                        TextField("Total reps", text: $reps)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: $note, axis: .vertical)
                        .lineLimit(3...10)
                }
                if let errorText {
                    Text(errorText).foregroundStyle(Theme.red)
                }
            }
            .navigationTitle("Edit workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
            .onAppear {
                name = record.name
                date = record.date
                reps = "\(record.reps)"
                note = record.note
                exercises = record.exercises
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { record.name = String(trimmed.prefix(80)) }
        record.date = date
        if let r = Int(reps.trimmingCharacters(in: .whitespaces)) { record.reps = max(0, r) }
        record.note = String(note.prefix(1000))
        if exercises != record.exercises { record.exercises = exercises }
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            errorText = "Could not save changes. Try again."
        }
    }
}

/// Whether finished pyramids are also saved to the Health app.
struct HealthSetting: View {
    @Environment(WorkoutController.self) private var controller

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Save workouts to Apple Health", isOn: Binding(
                get: { controller.preferences.saveToHealth },
                set: { var p = controller.preferences; p.saveToHealth = $0; controller.update(preferences: p) }
            ))
            .tint(Theme.red)
            .foregroundStyle(Theme.ink)
            Text("To keep the timer running while your phone is locked, each pyramid runs as an Apple Health workout, so allow Pyramid PT in Health when asked. Turning this off keeps workouts out of the Health app.")
                .font(.footnote)
                .foregroundStyle(Theme.mute)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
    }
}

private struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}
