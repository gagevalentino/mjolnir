import SwiftData
import SwiftUI

struct WorkoutDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]
    @Bindable var session: WorkoutSession

    @State private var isEditing = false
    @State private var isShowingDeleteConfirmation = false
    @State private var didDeleteWorkout = false

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            if didDeleteWorkout {
                EmptyView()
            } else if isEditing {
                WorkoutOverviewView(
                    session: session,
                    onResume: nil,
                    onConfirm: {
                        saveWorkout()
                        isEditing = false
                    },
                    onDeleteExercise: { deleteExercise($0) },
                    onDeleteSet: { deleteSet($0) },
                    onSaveEdits: saveWorkout,
                    title: "Edit workout",
                    subtitle: "Change saved workout details here. These edits update the local calendar history.",
                    confirmTitle: "Save Changes"
                )
            } else {
                detailContent
            }
        }
        .navigationTitle(didDeleteWorkout ? "Workout" : displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if !didDeleteWorkout {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isEditing ? "Done" : "Edit") {
                        if isEditing {
                            saveWorkout()
                        }
                        isEditing.toggle()
                    }
                }
            }
        }
        .alert("Delete this workout?", isPresented: $isShowingDeleteConfirmation) {
            Button("Delete Workout", role: .destructive) {
                deleteWorkout()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the completed workout from local history and returns to Calendar.")
        }
    }

    private var detailContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                WorkoutDetailHeader(session: session)
                    .hudPanel()

                if !session.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notes")
                            .font(.headline)
                            .foregroundStyle(AppTheme.text)
                        Text(session.notes)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.mutedText)
                    }
                    .hudPanel()
                }

                let exercises = session.exercises.sorted(by: { $0.orderIndex < $1.orderIndex })
                if exercises.isEmpty {
                    Text("No exercises logged.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.mutedText)
                        .hudPanel()
                } else {
                    ForEach(exercises) { exercise in
                        WorkoutDetailExerciseCard(
                            exercise: exercise,
                            session: session,
                            sessions: sessions
                        )
                            .hudPanel()
                    }
                }

                Button(role: .destructive) {
                    isShowingDeleteConfirmation = true
                } label: {
                    Label("Delete Workout", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(HUDButtonStyle())
                .foregroundStyle(AppTheme.red)
            }
            .padding()
        }
    }

    private var displayTitle: String {
        session.title.isEmpty ? "Workout" : session.title
    }

    // Calendar edits touch already-saved SwiftData objects. Save right away so leaving the screen does not lose small fixes.
    private func saveWorkout() {
        refreshMuscleGroups()

        do {
            try modelContext.save()
        } catch {
            print("Could not save workout edits: \(error.localizedDescription)")
        }
    }

    private func deleteWorkout() {
        didDeleteWorkout = true
        modelContext.delete(session)

        do {
            try modelContext.save()
        } catch {
            print("Could not delete workout: \(error.localizedDescription)")
        }

        dismiss()
    }

    private func deleteExercise(_ exercise: WorkoutExercise) {
        guard let parentSession = exercise.session else { return }

        parentSession.exercises.removeAll { $0.id == exercise.id }
        modelContext.delete(exercise)
        renumberExercises(in: parentSession)
        saveWorkout()
    }

    private func deleteSet(_ set: WorkoutSet) {
        guard let exercise = set.exercise else { return }

        exercise.sets.removeAll { $0.id == set.id }
        modelContext.delete(set)
        renumberSets(in: exercise)
        saveWorkout()
    }

    private func refreshMuscleGroups() {
        for exercise in session.exercises {
            exercise.muscleGroups = ReadinessCalculator.inferMuscleGroups(for: exercise.name).map(\.rawValue)
        }
    }

    private func renumberExercises(in session: WorkoutSession) {
        let orderedExercises = session.exercises.sorted { $0.orderIndex < $1.orderIndex }
        for (index, exercise) in orderedExercises.enumerated() {
            exercise.orderIndex = index
            renumberSets(in: exercise)
        }
    }

    private func renumberSets(in exercise: WorkoutExercise) {
        let orderedSets = exercise.sets.sorted { $0.orderIndex < $1.orderIndex }
        for (index, set) in orderedSets.enumerated() {
            set.orderIndex = index
        }
    }
}

private struct WorkoutDetailHeader: View {
    let session: WorkoutSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(session.title.isEmpty ? "Workout" : session.title)
                .font(.largeTitle.bold())
                .foregroundStyle(AppTheme.text)

            Text(session.startedAt.formatted(.dateTime.weekday(.wide).month(.wide).day().year().hour().minute()))
                .font(.subheadline)
                .foregroundStyle(AppTheme.mutedText)

            Text(workoutDetailSummary(for: session))
                .font(.headline)
                .foregroundStyle(AppTheme.green)

            if let perceivedEffort = session.perceivedEffort {
                Text("Perceived effort: \(perceivedEffort.clean)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AppTheme.amber)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WorkoutDetailExerciseCard: View {
    let exercise: WorkoutExercise
    let session: WorkoutSession
    let sessions: [WorkoutSession]

    var body: some View {
        let prKinds = ReadinessCalculator.prKindsForCompletedExercise(exercise, session: session, sessions: sessions)

        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 8) {
                    Text(exercise.name)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)

                    if !prKinds.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(ExercisePRKind.allCases, id: \.self) { kind in
                                if prKinds.contains(kind) {
                                    PRBadge(kind: kind)
                                }
                            }
                        }
                    }
                }

                if !exercise.muscleGroups.isEmpty {
                    Text(exercise.muscleGroups.map(\.capitalized).joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedText)
                }
            }

            if exercise.sets.isEmpty {
                Text("No sets logged.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedText)
            } else {
                ForEach(exercise.sets.sorted(by: { $0.orderIndex < $1.orderIndex })) { set in
                    WorkoutDetailSetRow(set: set)
                }
            }
        }
    }
}

private struct WorkoutDetailSetRow: View {
    let set: WorkoutSet

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Set \(set.orderIndex + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.green)

                Spacer()

                Text(workoutSetSummary(set))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(AppTheme.text)
                    .multilineTextAlignment(.trailing)
            }

            if !set.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(set.notes)
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedText)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppTheme.panelElevated)
        )
    }
}

private func workoutDetailSummary(for session: WorkoutSession) -> String {
    let setCount = session.exercises.reduce(0) { $0 + $1.sets.count }
    return "\(session.exercises.count) exercises - \(setCount) sets - \(workoutDetailMinutes(for: session)) min"
}

private func workoutDetailMinutes(for session: WorkoutSession) -> Int {
    let end = session.endedAt ?? session.startedAt
    return max(Int(end.timeIntervalSince(session.startedAt) / 60), 1)
}

private func workoutSetSummary(_ set: WorkoutSet) -> String {
    var pieces: [String] = []
    if let reps = set.reps { pieces.append("\(reps) reps") }
    if let weight = set.weight { pieces.append("\(weight.clean) \(set.weightUnit)") }
    if let duration = set.durationSeconds { pieces.append("\(duration)s") }
    if let distance = set.distance { pieces.append("\(distance.clean) distance") }
    if let rpe = set.rpe { pieces.append("RPE \(rpe.clean)") }
    return pieces.isEmpty ? "Logged" : pieces.joined(separator: " - ")
}
