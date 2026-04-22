import SwiftData
import SwiftUI

struct GymModeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]
    @StateObject private var manager = WorkoutSessionManager()
    @State private var liveStatusPulse = false
    @State private var pendingDeletion: PendingDeletionTarget?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                if let reviewSession = manager.reviewSession {
                    reviewWorkoutView(reviewSession)
                } else if let activeSession = manager.activeSession {
                    activeWorkoutView(activeSession)
                } else {
                    startView
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                manager.restoreSavedWorkout(using: modelContext)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    manager.restoreSavedWorkout(using: modelContext)
                } else if newPhase == .background {
                    manager.saveQuickEdits(using: modelContext)
                }
            }
        }
    }

    private func reviewWorkoutView(_ session: WorkoutSession) -> some View {
        VStack(spacing: 0) {
            statusPanel(isLive: false, showsWorkoutFeedback: false)
                .padding(.horizontal)
                .padding(.top)

            WorkoutOverviewView(
                session: session,
                onResume: { manager.resumeWorkout(using: modelContext) },
                onConfirm: { manager.confirmWorkout(using: modelContext) },
                onDeleteExercise: { manager.deleteExercise($0, using: modelContext) },
                onDeleteSet: { manager.deleteSet($0, using: modelContext) },
                onSaveEdits: { manager.saveQuickEdits(using: modelContext) }
            )

            manualEntryPanel
                .padding(.horizontal)
                .padding(.bottom)
        }
    }

    private var startView: some View {
        ScrollView {
            VStack(spacing: 18) {
                statusPanel(isLive: false, showsWorkoutFeedback: false)
                    .padding(.horizontal)

                VStack(spacing: 10) {
                    Text("Start workout")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(AppTheme.text)
                    Text("Tap the mic, say the lift naturally, tap again. Example: bench press 185 for 5 reps.")
                        .font(.system(size: 14, weight: .medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(AppTheme.mutedText)
                }
                .padding(.horizontal)

                Button {
                    manager.startWorkout(using: modelContext)
                } label: {
                    Text("Begin")
                }
                .buttonStyle(HUDButtonStyle(isPrimary: true))
                .padding(.horizontal)
            }
            .padding(.top, 12)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func activeWorkoutView(_ session: WorkoutSession) -> some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 16) {
                    statusPanel(isLive: true, showsWorkoutFeedback: true)
                    microphoneButton
                    liveExercisePanel(session)
                    manualEntryPanel

                    Button(role: .destructive) {
                        manager.endWorkoutForReview(using: modelContext)
                    } label: {
                        Text("End Workout")
                    }
                    .buttonStyle(HUDButtonStyle())
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)

            if let toastMessage = manager.loggedWorkoutToast {
                LoggedWorkoutToast(message: toastMessage)
                    .padding(.top, 8)
                    .padding(.horizontal, 14)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: manager.loggedWorkoutToast)
        .alert(
            "Delete exercise?",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingDeletion = nil
                    }
                }
            )
        ) {
            if let pendingDeletion {
                Button("Delete", role: .destructive) {
                    confirmDeletion(pendingDeletion, in: session)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingDeletion = nil
            }
        }
    }

    private func statusPanel(isLive: Bool, showsWorkoutFeedback: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 4) {
                    Text("Status:")
                        .foregroundStyle(AppTheme.green)
                    if isLive {
                        Text("Live")
                            .foregroundStyle(AppTheme.amber)
                            .opacity(liveStatusPulse ? 0.24 : 1)
                            .onAppear {
                                liveStatusPulse = false
                                withAnimation(.easeInOut(duration: 0.72).repeatForever(autoreverses: true)) {
                                    liveStatusPulse = true
                                }
                            }
                    } else {
                        Text("DOA")
                            .foregroundStyle(AppTheme.red)
                    }
                }
                .font(.caption.weight(.bold))

                Spacer()

                Circle()
                    .fill(isLive ? AppTheme.amber : AppTheme.red)
                    .opacity(isLive ? (liveStatusPulse ? 0.24 : 1) : 1)
                    .frame(width: 8, height: 8)
            }

            if showsWorkoutFeedback {
                Text(manager.statusMessage)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)

                Text(manager.liveTranscript.isEmpty ? "Transcript appears here after a mic capture." : manager.liveTranscript)
                    .font(.subheadline)
                    .foregroundStyle(manager.liveTranscript.isEmpty ? AppTheme.mutedText : AppTheme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 42, alignment: .topLeading)

                recoveryControls
            }
        }
        .hudPanel()
    }

    private var recoveryControls: some View {
        HStack {
            Spacer(minLength: 0)

            Button {
                manager.undoLastChange(using: modelContext)
            } label: {
                Label(manager.undoTitle ?? "Nothing To Undo", systemImage: "arrow.uturn.backward")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .buttonStyle(HUDButtonStyle())
            .frame(width: 240, height: 48)
            .disabled(manager.undoTitle == nil)

            Spacer(minLength: 0)
        }
    }

    private var microphoneButton: some View {
        Button {
            manager.toggleTapToTalk(using: modelContext)
        } label: {
            VStack(spacing: 8) {
                Image(systemName: manager.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 42, weight: .bold))
                Text(manager.isRecording ? "Tap to stop" : "Tap to talk")
                    .font(.headline)
            }
            .foregroundStyle(manager.isRecording ? Color.white : Color.black)
            .frame(width: 132, height: 132)
            .background(
                Circle()
                    .fill(manager.isRecording ? AppTheme.red : AppTheme.green)
                    .shadow(color: (manager.isRecording ? AppTheme.red : AppTheme.green).opacity(0.35), radius: 24)
            )
        }
        .buttonStyle(.plain)
        .padding(.vertical, 6)
    }

    private var manualEntryPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Manual input")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.green)

            TextField("Type: squat 225 for 5 reps", text: $manager.manualTranscript, axis: .vertical)
                .textFieldStyle(.plain)
                .foregroundStyle(AppTheme.text)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppTheme.background)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(AppTheme.line, lineWidth: 1)
                        )
                )

            Button {
                manager.parseManualTranscript(using: modelContext)
            } label: {
                Text("Enter")
            }
            .buttonStyle(HUDButtonStyle())
        }
        .hudPanel()
    }

    private func liveExercisePanel(_ session: WorkoutSession) -> some View {
        let totalSets = session.exercises.reduce(0) { partial, exercise in
            partial + exercise.sets.count
        }
        let totalVolume = session.exercises.reduce(0.0) { partial, exercise in
            partial + ReadinessCalculator.exerciseVolume(exercise)
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Workout progress")
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                    Text("\(session.exercises.count) exercises - \(totalSets) sets - \(formatVolume(totalVolume)) volume")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.mutedText)
                }

                Spacer()

                Text(session.startedAt, style: .timer)
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.green)
            }

            if session.exercises.isEmpty {
                Text("No exercises yet. Say something like: deadlift 315 for 2 reps.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.mutedText)
            } else {
                ForEach(liveWorkoutExercises(in: session)) { exercise in
                    ExerciseLiveCard(
                        exercise: exercise,
                        prKinds: ReadinessCalculator.prKindsForActiveExercise(
                            exercise,
                            sessions: sessions,
                            excludingSessionID: session.id
                        ),
                        onDeleteExercise: {
                            pendingDeletion = .exercise(
                                exerciseID: exercise.id,
                                exerciseName: exercise.name
                            )
                        },
                        onDeleteSet: { set in
                            pendingDeletion = .set(
                                setID: set.id,
                                exerciseID: exercise.id,
                                exerciseName: exercise.name,
                                setNumber: set.orderIndex + 1
                            )
                        },
                        onAdjustReps: { set, delta in manager.adjustReps(for: set, by: delta, using: modelContext) },
                        onAdjustWeight: { set, delta in manager.adjustWeight(for: set, by: delta, using: modelContext) },
                        onSaveEdits: { manager.saveQuickEdits(using: modelContext) }
                    )
                }
            }
        }
        .hudPanel()
    }

    private func liveWorkoutExercises(in session: WorkoutSession) -> [WorkoutExercise] {
        session.exercises.sorted { lhs, rhs in
            let lhsDate = latestLoggedDate(for: lhs)
            let rhsDate = latestLoggedDate(for: rhs)
            if lhsDate != rhsDate {
                return lhsDate > rhsDate
            }

            return lhs.orderIndex > rhs.orderIndex
        }
    }

    private func latestLoggedDate(for exercise: WorkoutExercise) -> Date {
        exercise.sets.map(\.createdAt).max() ?? exercise.createdAt
    }

    private func formatVolume(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted(.number))"
    }

    private func confirmDeletion(_ target: PendingDeletionTarget, in session: WorkoutSession) {
        defer { pendingDeletion = nil }

        switch target {
        case .exercise(let exerciseID, _):
            guard let exercise = session.exercises.first(where: { $0.id == exerciseID }) else {
                return
            }
            manager.deleteExercise(exercise, using: modelContext)
        case .set(let setID, let exerciseID, _, _):
            guard
                let exercise = session.exercises.first(where: { $0.id == exerciseID }),
                let set = exercise.sets.first(where: { $0.id == setID })
            else {
                return
            }
            manager.deleteSet(set, using: modelContext)
        }
    }
}

private enum PendingDeletionTarget: Identifiable {
    case exercise(exerciseID: UUID, exerciseName: String)
    case set(setID: UUID, exerciseID: UUID, exerciseName: String, setNumber: Int)

    var id: String {
        switch self {
        case .exercise(let exerciseID, _):
            return "exercise-\(exerciseID.uuidString)"
        case .set(let setID, _, _, _):
            return "set-\(setID.uuidString)"
        }
    }
}

private struct LoggedWorkoutToast: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.green)

            Text(message)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.text)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(AppTheme.panelElevated.opacity(0.96))
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(AppTheme.line, lineWidth: 1)
                )
        )
        .shadow(color: Color.black.opacity(0.24), radius: 8, y: 2)
    }
}

private struct MuscleGroupTag: View {
    let groups: [String]

    private var label: String {
        let cleanedGroups = groups
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).capitalized }
            .filter { !$0.isEmpty }

        guard let firstGroup = cleanedGroups.first else {
            return "Unmapped"
        }

        if cleanedGroups.count == 1 {
            return firstGroup
        }

        if cleanedGroups.count == 2 {
            return cleanedGroups.joined(separator: " + ")
        }

        return "\(firstGroup) +\(cleanedGroups.count - 1)"
    }

    private var isMapped: Bool {
        groups.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        Text(label)
            .font(.caption2.weight(.bold))
            .foregroundStyle(isMapped ? AppTheme.green : AppTheme.mutedText)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(isMapped ? AppTheme.green.opacity(0.12) : AppTheme.background.opacity(0.78))
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(isMapped ? AppTheme.green.opacity(0.42) : AppTheme.line, lineWidth: 1)
                    )
            )
            .accessibilityLabel(isMapped ? "Muscle group \(label)" : "Muscle group not mapped")
    }
}

private struct ExerciseLiveCard: View {
    @Bindable var exercise: WorkoutExercise
    let prKinds: Set<ExercisePRKind>
    let onDeleteExercise: () -> Void
    let onDeleteSet: (WorkoutSet) -> Void
    let onAdjustReps: (WorkoutSet, Int) -> Void
    let onAdjustWeight: (WorkoutSet, Double) -> Void
    let onSaveEdits: () -> Void

    private var totalVolume: Double {
        ReadinessCalculator.exerciseVolume(exercise)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Exercise name", text: $exercise.name)
                        .font(.headline)
                        .foregroundStyle(AppTheme.text)
                        .textFieldStyle(.plain)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(minHeight: 46)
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

                    Button(role: .destructive, action: onDeleteExercise) {
                        Text("🗑️")
                            .font(.system(size: 18))
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.red.opacity(0.16))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete exercise")
                }

                HStack(spacing: 8) {
                    Text("Volume \(formatVolume(totalVolume))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppTheme.greenSoft)

                    if prKinds.contains(.volume) {
                        PRBadge(kind: .volume)
                    }

                    if prKinds.contains(.weight) {
                        PRBadge(kind: .weight)
                    }

                    Spacer(minLength: 0)

                    if !exercise.muscleGroups.isEmpty {
                        MuscleGroupTag(groups: exercise.muscleGroups)
                    }
                }
            }

            if exercise.sets.isEmpty {
                Text("No sets logged for this exercise.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.mutedText)
            } else {
                ForEach(exercise.sets.sorted(by: { $0.orderIndex < $1.orderIndex })) { set in
                    QuickSetEditor(
                        set: set,
                        onDelete: { onDeleteSet(set) },
                        onAdjustReps: { onAdjustReps(set, $0) },
                        onAdjustWeight: { onAdjustWeight(set, $0) }
                    )
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppTheme.panelElevated)
        )
    }

    private func formatVolume(_ value: Double) -> String {
        "\(Int(value.rounded()).formatted(.number))"
    }
}

private struct QuickSetEditor: View {
    let set: WorkoutSet
    let onDelete: () -> Void
    let onAdjustReps: (Int) -> Void
    let onAdjustWeight: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Set \(set.orderIndex + 1)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.green)
                    Text(setSummary(set))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(AppTheme.text)
                }

                Spacer()

                Button(role: .destructive, action: onDelete) {
                    Text("🗑️")
                        .font(.system(size: 16))
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(AppTheme.red.opacity(0.16))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete set")
            }

            HStack(spacing: 8) {
                quickButton("-1 rep") { onAdjustReps(-1) }
                quickButton("+1 rep") { onAdjustReps(1) }
                quickButton("-5 lb") { onAdjustWeight(-5) }
                quickButton("+5 lb") { onAdjustWeight(5) }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppTheme.background.opacity(0.78))
        )
    }

    private func quickButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.text)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 38)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppTheme.panel)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(AppTheme.line, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func setSummary(_ set: WorkoutSet) -> String {
        var pieces: [String] = []
        if let reps = set.reps { pieces.append("\(reps) reps") }
        if let weight = set.weight { pieces.append("\(weight.clean) \(set.weightUnit)") }
        if let duration = set.durationSeconds { pieces.append("\(duration)s") }
        if let rpe = set.rpe { pieces.append("RPE \(rpe.clean)") }
        return pieces.isEmpty ? "Logged" : pieces.joined(separator: " - ")
    }
}
