import SwiftData
import SwiftUI

/// The History tab: every saved workout, grouped by day.
struct SavedWorkoutsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutRecord.date, order: .reverse) private var records: [WorkoutRecord]
    @State private var editing: WorkoutRecord?
    @State private var errorText: String?
    @State private var sharing: SharedFile?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Side by side, or stacked at accessibility text sizes.
    private var tilesLayout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    tilesLayout {
                        SummaryTile(value: records.count, label: records.count == 1 ? "workout" : "workouts")
                        SummaryTile(value: records.reduce(0) { $0 + $1.reps }, label: "total reps")
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    if records.isEmpty {
                        Text("No workouts yet. Finish some steps and tap Save workout.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.mute)
                            .listRowInsets(EdgeInsets(top: 12, leading: 4, bottom: 0, trailing: 4))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }

                ForEach(days, id: \.day) { group in
                    Section {
                        ForEach(group.records) { record in
                            row(record)
                        }
                    } header: {
                        FormHeader(dayTitle(group.day))
                    }
                }

                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(Theme.red)
                        .listRowBackground(Color.clear)
                }

                Section {
                    HealthSetting()
                } header: {
                    FormHeader("Apple Health")
                } footer: {
                    if Persistence.isTemporary {
                        Text("Your history couldn't be opened, so workouts saved now will be lost when the app closes.")
                            .foregroundStyle(Theme.red)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.large)
            .sheet(item: $sharing) { file in
                GarminImportSheet(fileURL: file.url)
            }
            .sheet(item: $editing) { record in
                EditWorkoutView(record: record)
            }
        }
    }

    /// Workouts grouped by calendar day, newest first.
    private var days: [(day: Date, records: [WorkoutRecord])] {
        let calendar = Calendar.current
        var groups: [(day: Date, records: [WorkoutRecord])] = []
        for record in records {
            let day = calendar.startOfDay(for: record.date)
            if groups.last?.day == day {
                groups[groups.count - 1].records.append(record)
            } else {
                groups.append((day, [record]))
            }
        }
        return groups
    }

    /// "Tuesday, December 1", with the year when it isn't this year.
    private func dayTitle(_ day: Date) -> String {
        let thisYear = Calendar.current.isDate(day, equalTo: .now, toGranularity: .year)
        let style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        return day.formatted(thisYear ? style : style.year())
    }

    private func row(_ w: WorkoutRecord) -> some View {
        Button {
            editing = w
        } label: {
            WorkoutRow(record: w)
        }
        .tint(Theme.ink)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                delete(w)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                shareToGarmin(w)
            } label: {
                Label("Garmin", systemImage: "square.and.arrow.up")
            }
            .tint(Theme.blue)
        }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editing = w }
            Button("Export to Garmin", systemImage: "square.and.arrow.up") { shareToGarmin(w) }
            Button("Delete", systemImage: "trash", role: .destructive) { delete(w) }
        }
        .accessibilityHint("Opens the workout to edit")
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

    private func delete(_ w: WorkoutRecord) {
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

/// A big number with a label under it, on a rounded card.
struct SummaryTile: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)")
                .font(Theme.number(44))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

/// One saved workout in the History list.
struct WorkoutRow: View {
    let record: WorkoutRecord
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            // Too big for one line: details first, then the rep count under them.
            VStack(alignment: .leading, spacing: 6) {
                details
                reps
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 12) {
                PyramidGlyph()
                details
                Spacer(minLength: 8)
                reps
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
    }

    private var details: some View {
        let w = record
        return VStack(alignment: .leading, spacing: 2) {
                Text(w.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Text("\(w.date.formatted(date: .omitted, time: .shortened)) · \(w.stepsDone)/\(w.stepsTotal) steps · \(Format.duration(w.durationSec))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.mute)
                let named = w.exercises.filter { $0.exercise != .none }
                if !named.isEmpty {
                    Text(w.exercises.count > 1
                         ? w.repsByExercise.map { $0.exercise.count($0.reps) }.joined(separator: " · ")
                         : named.map(\.exercise.label).joined(separator: " + "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.red)
                }
                if !w.note.isEmpty {
                    Text(w.note)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                }
            }
    }

    private var reps: some View {
        let compact = typeSize.isAccessibilitySize
        let layout = compact
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
            : AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
        return layout {
            Text("\(record.reps)")
                .font(.title.bold().monospacedDigit())
                .foregroundStyle(Theme.ink)
            Text(record.reps == 1 ? "rep" : "reps")
                .font(.caption)
                .foregroundStyle(Theme.mute)
        }
    }
}

/// A tiny red 1-2-1 pyramid of plates on a light red rounded square.
struct PyramidGlyph: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            column(1)
            column(2)
            column(1)
        }
        .frame(width: 40, height: 40)
        .background(Theme.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }

    private func column(_ level: Int) -> some View {
        VStack(spacing: 2) {
            ForEach(0..<level, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1.5).fill(Theme.red).frame(width: 8, height: 5)
            }
        }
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
    @State private var confirmOff = false

    var body: some View {
        Toggle("Save workouts to Health", isOn: Binding(
            get: { controller.preferences.saveToHealth },
            set: { on in
                if on { set(true) } else { confirmOff = true }  // turning off asks first
            }
        ))
        .tint(Theme.red)
        .foregroundStyle(Theme.ink)
        .alert("Stop saving to Apple Health?", isPresented: $confirmOff) {
            Button("Turn off", role: .destructive) { set(false) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("New workouts won't appear in the Health app. The timer still runs while your phone is locked.")
        }
    }

    private func set(_ on: Bool) {
        var p = controller.preferences
        p.saveToHealth = on
        controller.update(preferences: p)
    }
}

private struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}
