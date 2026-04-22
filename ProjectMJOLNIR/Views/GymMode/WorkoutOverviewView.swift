import SwiftData
import SwiftUI

struct WorkoutOverviewView: View {
    @Bindable var session: WorkoutSession
    let onResume: (() -> Void)?
    let onConfirm: () -> Void
    let onDeleteExercise: (WorkoutExercise) -> Void
    let onDeleteSet: (WorkoutSet) -> Void
    let onSaveEdits: () -> Void
    var title = "Review workout"
    var subtitle = ""
    var confirmTitle = "Confirm"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.largeTitle.bold())
                        .foregroundStyle(AppTheme.text)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.mutedText)
                    }
                }

                overviewHeader
                    .hudPanel()

                if session.exercises.isEmpty {
                    Text("No exercises logged yet.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.mutedText)
                        .hudPanel()
                } else {
                    ForEach(session.exercises.sorted(by: { $0.orderIndex < $1.orderIndex })) { exercise in
                        WorkoutExerciseEditor(
                            exercise: exercise,
                            onDelete: { onDeleteExercise(exercise) },
                            onDeleteSet: onDeleteSet,
                            onSaveEdits: onSaveEdits
                        )
                            .hudPanel()
                    }
                }

                HStack(spacing: 12) {
                    if let onResume {
                        Button {
                            onResume()
                        } label: {
                            Text("Resume")
                        }
                        .buttonStyle(HUDButtonStyle())
                    }

                    Button {
                        onConfirm()
                    } label: {
                        Text(confirmTitle)
                    }
                    .buttonStyle(HUDButtonStyle(isPrimary: true))
                }
            }
            .padding()
        }
    }

    private var overviewHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            labeledField("Workout name") {
                TextField("Workout name", text: $session.title)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(fieldBackground)
                    .onSubmit(onSaveEdits)
                    .onChange(of: session.title) { _, _ in
                        onSaveEdits()
                    }
            }

            labeledField("Perceived effort") {
                TextField("1-10", text: perceivedEffortText)
                    .keyboardType(.decimalPad)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(fieldBackground)
            }

            Text(summary)
                .font(.caption)
                .foregroundStyle(AppTheme.mutedText)

            TextField("Notes", text: $session.notes, axis: .vertical)
                .foregroundStyle(AppTheme.text)
                .textFieldStyle(.plain)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppTheme.background)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(AppTheme.line, lineWidth: 1)
                        )
                )
                .onSubmit(onSaveEdits)
                .onChange(of: session.notes) { _, _ in
                    onSaveEdits()
                }
        }
    }

    private func labeledField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(AppTheme.mutedText)
            content()
        }
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(AppTheme.background)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AppTheme.line, lineWidth: 1)
            )
    }

    private var perceivedEffortText: Binding<String> {
        Binding(
            get: { session.perceivedEffort.map { $0.clean } ?? "" },
            set: {
                let filtered = $0.filterNumericDecimal
                session.perceivedEffort = filtered.isEmpty ? nil : Double(filtered)
                onSaveEdits()
            }
        )
    }

    private var summary: String {
        let setCount = session.exercises.reduce(0) { $0 + $1.sets.count }
        let end = session.endedAt ?? .now
        let minutes = max(Int(end.timeIntervalSince(session.startedAt) / 60), 1)
        return "\(session.exercises.count) exercises - \(setCount) sets - \(minutes) min"
    }
}

private struct WorkoutExerciseEditor: View {
    @Bindable var exercise: WorkoutExercise
    let onDelete: () -> Void
    let onDeleteSet: (WorkoutSet) -> Void
    let onSaveEdits: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit exercise")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.green)

            HStack(alignment: .top, spacing: 10) {
                TextField("Exercise name", text: $exercise.name)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .frame(minHeight: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.background)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(AppTheme.line, lineWidth: 1)
                            )
                    )
                    .onSubmit(onSaveEdits)
                    .onChange(of: exercise.name) { _, _ in
                        onSaveEdits()
                    }

                Button(role: .destructive, action: onDelete) {
                    Label("Delete exercise", systemImage: "trash")
                        .font(.caption.weight(.bold))
                        .frame(minWidth: 112, minHeight: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.red.opacity(0.16))
                        )
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppTheme.red)
                .accessibilityLabel("Delete exercise")
            }

            if exercise.sets.isEmpty {
                Text("No sets logged for this exercise.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedText)
            } else {
                ForEach(exercise.sets.sorted(by: { $0.orderIndex < $1.orderIndex })) { set in
                    WorkoutSetEditor(
                        set: set,
                        onDelete: { onDeleteSet(set) },
                        onSaveEdits: onSaveEdits
                    )
                }
            }
        }
    }
}

private struct WorkoutSetEditor: View {
    @Bindable var set: WorkoutSet
    let onDelete: () -> Void
    let onSaveEdits: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Set \(set.orderIndex + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.green)

                Spacer()

                Button(role: .destructive, action: onDelete) {
                    Label("Delete set", systemImage: "trash")
                        .font(.caption.weight(.bold))
                        .frame(minWidth: 96, minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.red.opacity(0.16))
                        )
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppTheme.red)
                .accessibilityLabel("Delete set")
            }

            HStack(spacing: 10) {
                editableField("Reps", text: repsText)
                editableField("Weight", text: weightText)
                editableField("Unit", text: unitText)
            }

            TextField("Set notes", text: $set.notes, axis: .vertical)
                .font(.caption)
                .foregroundStyle(AppTheme.text)
                .textFieldStyle(.plain)
                .padding(10)
                .background(fieldBackground)
                .onSubmit(onSaveEdits)
                .onChange(of: set.notes) { _, _ in
                    onSaveEdits()
                }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppTheme.panelElevated)
        )
    }

    private func editableField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(AppTheme.mutedText)
            TextField(label, text: text)
                .keyboardType(.decimalPad)
                .font(.caption.monospacedDigit())
                .foregroundStyle(AppTheme.text)
                .textFieldStyle(.plain)
                .padding(8)
                .frame(minHeight: 36)
                .background(fieldBackground)
        }
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(AppTheme.background)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AppTheme.line, lineWidth: 1)
            )
    }

    private var repsText: Binding<String> {
        Binding(
            get: { set.reps.map(String.init) ?? "" },
            set: {
                set.reps = Int($0.digitsOnly)
                onSaveEdits()
            }
        )
    }

    private var weightText: Binding<String> {
        Binding(
            get: { set.weight.map { $0.clean } ?? "" },
            set: {
                set.weight = Double($0.filterNumericDecimal)
                onSaveEdits()
            }
        )
    }

    private var unitText: Binding<String> {
        Binding(
            get: { set.weightUnit },
            set: {
                set.weightUnit = $0.isEmpty ? "lb" : $0
                onSaveEdits()
            }
        )
    }

}

private extension String {
    var digitsOnly: String {
        filter(\.isNumber)
    }

    var filterNumericDecimal: String {
        filter { $0.isNumber || $0 == "." }
    }
}
