import Foundation
import SwiftData

@MainActor
final class WorkoutSessionManager: ObservableObject {
    @Published var activeSession: WorkoutSession?
    @Published var reviewSession: WorkoutSession?
    @Published var liveTranscript = ""
    @Published var statusMessage = "Ready"
    @Published var isRecording = false
    @Published var manualTranscript = ""
    @Published private(set) var undoTitle: String?
    @Published private(set) var loggedWorkoutToast: String?

    private let parser: WorkoutParsingService
    private let transcriber: SpeechTranscribing
    private let encoder = JSONEncoder()
    private var undoStack: [WorkoutUndoItem] = []
    private var loggedWorkoutToastTask: Task<Void, Never>?

    init(
        parser: WorkoutParsingService = WorkoutParsingServiceFactory.makeDefault(),
        transcriber: SpeechTranscribing = NativeSpeechTranscriptionService()
    ) {
        self.parser = parser
        self.transcriber = transcriber
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        self.transcriber.onPartialTranscript = { [weak self] partial in
            Task { @MainActor in
                self?.liveTranscript = partial
                if !partial.isEmpty {
                    self?.statusMessage = "Listening..."
                }
            }
        }
    }

    func startWorkout(using context: ModelContext) {
        guard !restoreSavedWorkout(using: context) else { return }

        let session = WorkoutSession(startedAt: .now, title: "Workout")
        context.insert(session)
        activeSession = session
        reviewSession = nil
        liveTranscript = ""
        clearUndoStack()
        clearLoggedToast()
        statusMessage = "Workout started. Tap mic, speak, tap again."
        save(context)
    }

    @discardableResult
    func restoreSavedWorkout(using context: ModelContext) -> Bool {
        if reviewSession != nil || activeSession != nil {
            return true
        }

        // SwiftData keeps the row on disk; this reconnects the screen after app relaunch.
        do {
            if let reviewingSession = try latestSavedSession(with: .reviewing, using: context) {
                reviewSession = reviewingSession
                activeSession = nil
                statusMessage = "Recovered workout review."
                return true
            }

            if let activeWorkout = try latestSavedSession(with: .active, using: context) {
                activeSession = activeWorkout
                reviewSession = nil
                statusMessage = "Live"
                return true
            }
        } catch {
            statusMessage = "Could not recover workout: \(error.localizedDescription)"
        }

        return false
    }

    func toggleTapToTalk(using context: ModelContext) {
        guard activeSession != nil else { return }

        Task {
            if isRecording {
                await stopTapToTalk(using: context)
            } else {
                await startTapToTalk()
            }
        }
    }

    func parseManualTranscript(using context: ModelContext) {
        let text = manualTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        if activeSession == nil {
            if reviewSession != nil {
                resumeWorkout(using: context)
            } else {
                startWorkout(using: context)
            }
        }

        manualTranscript = ""
        Task {
            await handleTranscript(text, using: context)
        }
    }

    func useSample(_ text: String, using context: ModelContext) {
        Task {
            await handleTranscript(text, using: context)
        }
    }

    func endWorkoutForReview(using context: ModelContext) {
        guard let session = activeSession else { return }
        session.status = .reviewing
        session.endedAt = .now
        reviewSession = session
        statusMessage = "Review the workout, edit mistakes, then confirm."
        save(context)
    }

    func resumeWorkout(using context: ModelContext) {
        guard let session = reviewSession else { return }
        session.status = .active
        session.endedAt = nil
        activeSession = session
        reviewSession = nil
        statusMessage = "Workout resumed."
        save(context)
    }

    func confirmWorkout(using context: ModelContext) {
        guard let session = reviewSession else { return }
        for exercise in session.exercises {
            exercise.muscleGroups = ReadinessCalculator.inferMuscleGroups(for: exercise.name).map(\.rawValue)
        }
        session.status = .completed
        if session.endedAt == nil {
            session.endedAt = .now
        }
        activeSession = nil
        reviewSession = nil
        liveTranscript = ""
        clearUndoStack()
        clearLoggedToast()
        statusMessage = "Workout saved."
        save(context)
    }

    func saveQuickEdits(using context: ModelContext) {
        refreshMuscleGroups()
        save(context)
    }

    func deleteExercise(_ exercise: WorkoutExercise, using context: ModelContext) {
        guard let session = exercise.session ?? session(containing: exercise) else { return }

        pushUndo(
            title: "Restore \(exercise.name)",
            operation: .restoreExercise(sessionID: session.id, snapshot: ExerciseSnapshot(exercise))
        )
        session.exercises.removeAll { $0.id == exercise.id }
        context.delete(exercise)
        renumberExercises(in: session)
        statusMessage = "Deleted exercise."
        save(context)
    }

    func deleteSet(_ set: WorkoutSet, using context: ModelContext) {
        guard let exercise = set.exercise ?? exercise(containing: set) else { return }

        pushUndo(
            title: "Restore Set \(set.orderIndex + 1)",
            operation: .restoreSet(exerciseID: exercise.id, snapshot: SetSnapshot(set))
        )
        exercise.sets.removeAll { $0.id == set.id }
        context.delete(set)
        renumberSets(in: exercise)
        statusMessage = "Deleted set."
        save(context)
    }

    func adjustReps(for set: WorkoutSet, by delta: Int, using context: ModelContext) {
        let adjusted = (set.reps ?? 0) + delta
        set.reps = adjusted > 0 ? adjusted : nil
        save(context)
    }

    func adjustWeight(for set: WorkoutSet, by delta: Double, using context: ModelContext) {
        let adjusted = (set.weight ?? 0) + delta
        set.weight = adjusted > 0 ? adjusted : nil
        if set.weightUnit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            set.weightUnit = "lb"
        }
        save(context)
    }

    func undoLastChange(using context: ModelContext) {
        guard let undoItem = undoStack.popLast() else {
            statusMessage = "Nothing to undo."
            refreshUndoTitle()
            return
        }

        applyUndo(undoItem.operation, using: context)
        refreshUndoTitle()
        statusMessage = "Undid: \(undoItem.title)."
        save(context)
    }

    func clearStatusMessage() {
        statusMessage = isRecording ? "Listening..." : "Ready"
        clearLoggedToast()
    }

    private func startTapToTalk() async {
        do {
            liveTranscript = ""
            statusMessage = "Listening..."
            try await transcriber.startRecording()
            isRecording = true
        } catch {
            isRecording = false
            statusMessage = error.localizedDescription
        }
    }

    private func stopTapToTalk(using context: ModelContext) async {
        do {
            statusMessage = "Parsing..."
            let transcript = try await transcriber.stopRecording()
            isRecording = false
            await handleTranscript(transcript, using: context)
        } catch {
            isRecording = false
            statusMessage = error.localizedDescription
        }
    }

    private func handleTranscript(_ text: String, using context: ModelContext) async {
        guard let session = activeSession else { return }

        let event = TranscriptEvent(rawText: text)
        session.transcriptEvents.append(event)

        do {
            let snapshot = WorkoutSessionSnapshot(session: session)
            let batch = try await parser.parse(transcript: text, sessionSnapshot: snapshot)
            try WorkoutActionValidator.validate(batch, against: session)
            try apply(batch, to: session, using: context)

            event.parserStatus = .parsed
            event.actionPayloadJSON = String(data: try encoder.encode(batch), encoding: .utf8) ?? ""
            let completedSessions = (try? completedSessionsForPR(using: context, excludingSessionID: session.id)) ?? []
            let feedback = status(for: batch)
            if let toastMessage = loggedExerciseSummary(for: batch, completedSessions: completedSessions) {
                showLoggedToast(toastMessage)
                if feedback.hasPrefix("Added ") || feedback.hasPrefix("Logged ") || feedback.hasPrefix("Applied ") {
                    statusMessage = "Live"
                } else {
                    statusMessage = feedback
                }
            } else {
                clearLoggedToast()
                statusMessage = feedback
            }
        } catch {
            event.parserStatus = .rejected
            event.errorMessage = error.localizedDescription
            clearLoggedToast()
            statusMessage = error.localizedDescription
        }

        liveTranscript = text
        save(context)
    }

    private func apply(_ batch: WorkoutActionBatch, to session: WorkoutSession, using context: ModelContext) throws {
        for payload in batch.actions {
            try apply(payload, to: session, using: context)
        }
    }

    private func apply(_ payload: WorkoutActionPayload, to session: WorkoutSession, using context: ModelContext) throws {
        switch payload.action {
        case .addExercise:
            let existing = exerciseIfPresent(named: payload.exerciseName ?? "", in: session)
            let parsedExercise = exercise(named: payload.exerciseName ?? "", in: session)
            if existing == nil {
                pushUndo(
                    title: "Remove \(parsedExercise.name)",
                    operation: .deleteExercise(sessionID: session.id, exerciseID: parsedExercise.id)
                )
            }

        case .addSet:
            let existing = exerciseIfPresent(named: payload.exerciseName ?? "", in: session)
            let exercise = exercise(named: payload.exerciseName ?? "", in: session)
            let repeatCount = payload.repeatCount ?? 1
            var addedSetIDs: [UUID] = []
            for _ in 0..<repeatCount {
                let newSet = makeWorkoutSet(from: payload.set, orderIndex: exercise.sets.count)
                exercise.sets.append(newSet)
                addedSetIDs.append(newSet.id)
            }

            if existing == nil {
                pushUndo(
                    title: "Remove \(exercise.name)",
                    operation: .deleteExercise(sessionID: session.id, exerciseID: exercise.id)
                )
            } else if addedSetIDs.count == 1, let setID = addedSetIDs.first {
                pushUndo(
                    title: "Remove last logged set",
                    operation: .deleteSet(exerciseID: exercise.id, setID: setID)
                )
            } else {
                pushUndo(
                    title: "Remove \(addedSetIDs.count) logged sets",
                    operation: .deleteSets(exerciseID: exercise.id, setIDs: addedSetIDs)
                )
            }

        case .updateExercise:
            guard let exercise = exerciseIfPresent(named: payload.exerciseName ?? "", in: session),
                  let newName = payload.newExerciseName?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !newName.isEmpty else {
                throw WorkoutActionValidationError.missingExercise
            }

            pushUndo(
                title: "Restore \(exercise.name)",
                operation: .restoreExerciseValues(exerciseID: exercise.id, snapshot: ExerciseSnapshot(exercise))
            )
            exercise.name = newName
            exercise.muscleGroups = ReadinessCalculator.inferMuscleGroups(for: newName).map(\.rawValue)

        case .updateSet:
            let targetSet = try WorkoutActionValidator.targetSet(for: payload, in: session)
            pushUndo(
                title: "Restore Set \(targetSet.orderIndex + 1)",
                operation: .restoreSetValues(setID: targetSet.id, snapshot: SetSnapshot(targetSet))
            )
            applySetPayload(payload.set, to: targetSet)

        case .updateLastSet:
            guard let lastExercise = session.exercises.sorted(by: { $0.orderIndex < $1.orderIndex }).last,
                  let lastSet = lastExercise.sets.sorted(by: { $0.orderIndex < $1.orderIndex }).last else {
                throw WorkoutActionValidationError.missingLastSet
            }

            pushUndo(
                title: "Restore last set",
                operation: .restoreSetValues(setID: lastSet.id, snapshot: SetSnapshot(lastSet))
            )
            if let reps = payload.set?.reps { lastSet.reps = reps }
            if let weight = payload.set?.weight { lastSet.weight = weight }
            if let unit = payload.set?.unit { lastSet.weightUnit = unit }
            if let duration = payload.set?.durationSeconds { lastSet.durationSeconds = duration }
            if let rpe = payload.set?.rpe { lastSet.rpe = rpe }

        case .deleteExercise:
            guard let exercise = exerciseIfPresent(named: payload.exerciseName ?? "", in: session) else {
                throw WorkoutActionValidationError.missingExercise
            }

            pushUndo(
                title: "Restore \(exercise.name)",
                operation: .restoreExercise(sessionID: session.id, snapshot: ExerciseSnapshot(exercise))
            )
            session.exercises.removeAll { $0.id == exercise.id }
            context.delete(exercise)
            renumberExercises(in: session)

        case .deleteSet:
            let targetSet = try WorkoutActionValidator.targetSet(for: payload, in: session)
            guard let exercise = targetSet.exercise ?? exercise(containing: targetSet) else {
                throw WorkoutActionValidationError.missingSet
            }

            pushUndo(
                title: "Restore Set \(targetSet.orderIndex + 1)",
                operation: .restoreSet(exerciseID: exercise.id, snapshot: SetSnapshot(targetSet))
            )
            exercise.sets.removeAll { $0.id == targetSet.id }
            context.delete(targetSet)
            renumberSets(in: exercise)

        case .finishWorkout:
            pushUndo(
                title: "Resume workout",
                operation: .restoreSessionState(
                    sessionID: session.id,
                    statusRaw: session.statusRaw,
                    endedAt: session.endedAt
                )
            )
            session.status = .reviewing
            session.endedAt = .now
            reviewSession = session

        case .clarify:
            break
        }
    }

    private func makeWorkoutSet(from payload: WorkoutSetPayload?, orderIndex: Int) -> WorkoutSet {
        WorkoutSet(
            orderIndex: orderIndex,
            reps: payload?.reps,
            weight: payload?.weight,
            weightUnit: payload?.unit ?? "lb",
            durationSeconds: payload?.durationSeconds,
            distance: nil,
            rpe: payload?.rpe,
            notes: ""
        )
    }

    private func applySetPayload(_ payload: WorkoutSetPayload?, to set: WorkoutSet) {
        if let reps = payload?.reps { set.reps = reps }
        if let weight = payload?.weight { set.weight = weight }
        if let unit = payload?.unit { set.weightUnit = unit }
        if let duration = payload?.durationSeconds { set.durationSeconds = duration }
        if let rpe = payload?.rpe { set.rpe = rpe }
    }

    private func exerciseIfPresent(named rawName: String, in session: WorkoutSession) -> WorkoutExercise? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        return session.exercises.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func exercise(named rawName: String, in session: WorkoutSession) -> WorkoutExercise {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = exerciseIfPresent(named: rawName, in: session) {
            return existing
        }

        let inferredGroups = ReadinessCalculator.inferMuscleGroups(for: name).map(\.rawValue)
        let exercise = WorkoutExercise(
            name: name,
            orderIndex: session.exercises.count,
            muscleGroups: inferredGroups
        )
        session.exercises.append(exercise)
        return exercise
    }

    private func latestSavedSession(with status: WorkoutSessionStatus, using context: ModelContext) throws -> WorkoutSession? {
        let statusRaw = status.rawValue
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { session in
                session.statusRaw == statusRaw
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func session(containing exercise: WorkoutExercise) -> WorkoutSession? {
        [activeSession, reviewSession]
            .compactMap(\.self)
            .first { session in
                session.exercises.contains { $0.id == exercise.id }
            }
    }

    private func exercise(containing set: WorkoutSet) -> WorkoutExercise? {
        [activeSession, reviewSession]
            .compactMap(\.self)
            .flatMap(\.exercises)
            .first { exercise in
                exercise.sets.contains { $0.id == set.id }
            }
    }

    private func session(with id: UUID) -> WorkoutSession? {
        [activeSession, reviewSession]
            .compactMap(\.self)
            .first { $0.id == id }
    }

    private func exercise(with id: UUID) -> WorkoutExercise? {
        [activeSession, reviewSession]
            .compactMap(\.self)
            .flatMap(\.exercises)
            .first { $0.id == id }
    }

    private func set(with id: UUID) -> WorkoutSet? {
        [activeSession, reviewSession]
            .compactMap(\.self)
            .flatMap(\.exercises)
            .flatMap(\.sets)
            .first { $0.id == id }
    }

    private func refreshMuscleGroups() {
        let sessions = [activeSession, reviewSession].compactMap(\.self)
        for session in sessions {
            for exercise in session.exercises {
                exercise.muscleGroups = ReadinessCalculator.inferMuscleGroups(for: exercise.name).map(\.rawValue)
            }
        }
    }

    private func renumberExercises(in session: WorkoutSession) {
        // Delete can leave gaps like Set 1, Set 3. Reindex so the gym UI stays readable.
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

    private func status(for batch: WorkoutActionBatch) -> String {
        if batch.actions.count > 1 {
            return "Applied \(batch.actions.count) workout updates."
        }

        guard let payload = batch.actions.first else {
            return "No workout update applied."
        }

        switch payload.action {
        case .addExercise:
            return "Added \(payload.exerciseName ?? "exercise")."
        case .addSet:
            if let repeatCount = payload.repeatCount, repeatCount > 1 {
                return "Logged \(repeatCount) sets for \(payload.exerciseName ?? "exercise")."
            } else {
                return "Logged set for \(payload.exerciseName ?? "exercise")."
            }
        case .updateExercise:
            return "Updated \(payload.exerciseName ?? "exercise")."
        case .updateSet:
            return "Updated set."
        case .updateLastSet:
            return "Updated last set."
        case .deleteExercise:
            return "Deleted \(payload.exerciseName ?? "exercise")."
        case .deleteSet:
            return "Deleted set."
        case .finishWorkout:
            return "Workout ready for review."
        case .clarify:
            return payload.clarificationQuestion ?? "Need a little more detail."
        }
    }

    private func loggedExerciseSummary(for batch: WorkoutActionBatch, completedSessions: [WorkoutSession]) -> String? {
        var exerciseNames: [String] = []
        var prKindsByExercise: [String: Set<ExercisePRKind>] = [:]

        for payload in batch.actions {
            guard payload.action == .addExercise || payload.action == .addSet else { continue }
            let name = (payload.exerciseName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }

            let alreadyIncluded = exerciseNames.contains { existing in
                existing.caseInsensitiveCompare(name) == .orderedSame
            }
            if !alreadyIncluded {
                exerciseNames.append(name)
            }

            guard payload.action == .addSet else { continue }
            let baseline = ReadinessCalculator.bestForExerciseName(
                name,
                sessions: completedSessions,
                before: nil,
                excludingSessionID: nil
            )

            if let weight = payload.set?.weight, weight > baseline.weight {
                prKindsByExercise[name, default: []].insert(.weight)
            }

            let reps = payload.set?.reps ?? 0
            let weight = payload.set?.weight ?? 0
            let setVolume = Double(reps) * weight
            if setVolume > 0, setVolume > baseline.volume {
                prKindsByExercise[name, default: []].insert(.volume)
            }
        }

        guard !exerciseNames.isEmpty else { return nil }

        if exerciseNames.count == 1, let first = exerciseNames.first {
            let kinds = prKindsByExercise[first] ?? []
            if kinds.isEmpty {
                return "Logged \(first)."
            }
            return "Logged \(first). \(prLabel(for: kinds))"
        }

        let prCount = prKindsByExercise.values.reduce(0) { $0 + $1.count }
        if prCount > 0 {
            return "Logged \(exerciseNames.joined(separator: ", ")). \(prCount) PR\(prCount == 1 ? "" : "s")."
        }
        return "Logged \(exerciseNames.joined(separator: ", "))."
    }

    private func prLabel(for kinds: Set<ExercisePRKind>) -> String {
        let orderedKinds = ExercisePRKind.allCases.filter { kinds.contains($0) }
        guard !orderedKinds.isEmpty else { return "" }
        if orderedKinds.count == 1, let kind = orderedKinds.first {
            return "\(kind.label)."
        }
        let joined = orderedKinds.map(\.label).joined(separator: " + ")
        return "\(joined)."
    }

    private func completedSessionsForPR(using context: ModelContext, excludingSessionID: UUID) throws -> [WorkoutSession] {
        let completedStatus = WorkoutSessionStatus.completed.rawValue
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { session in
                session.statusRaw == completedStatus
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )

        return try context.fetch(descriptor).filter { $0.id != excludingSessionID }
    }

    private func showLoggedToast(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        loggedWorkoutToast = trimmed
        loggedWorkoutToastTask?.cancel()
        loggedWorkoutToastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }

            await MainActor.run {
                self?.loggedWorkoutToast = nil
                self?.loggedWorkoutToastTask = nil
            }
        }
    }

    private func clearLoggedToast() {
        loggedWorkoutToastTask?.cancel()
        loggedWorkoutToastTask = nil
        loggedWorkoutToast = nil
    }

    private func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            statusMessage = "Save failed: \(error.localizedDescription)"
        }
    }

    private func pushUndo(title: String, operation: UndoOperation) {
        undoStack.append(WorkoutUndoItem(title: title, operation: operation))
        if undoStack.count > 12 {
            undoStack.removeFirst()
        }
        refreshUndoTitle()
    }

    private func clearUndoStack() {
        undoStack.removeAll()
        refreshUndoTitle()
    }

    private func refreshUndoTitle() {
        undoTitle = undoStack.last?.title
    }

    private func applyUndo(_ operation: UndoOperation, using context: ModelContext) {
        switch operation {
        case .restoreExercise(let sessionID, let snapshot):
            guard let session = session(with: sessionID) else { return }
            let exercise = snapshot.makeExercise()
            context.insert(exercise)
            session.exercises.append(exercise)
            renumberExercises(in: session)

        case .restoreSet(let exerciseID, let snapshot):
            guard let exercise = exercise(with: exerciseID) else { return }
            let set = snapshot.makeSet()
            context.insert(set)
            exercise.sets.append(set)
            renumberSets(in: exercise)

        case .deleteExercise(let sessionID, let exerciseID):
            guard let session = session(with: sessionID),
                  let exercise = session.exercises.first(where: { $0.id == exerciseID }) else { return }
            session.exercises.removeAll { $0.id == exerciseID }
            context.delete(exercise)
            renumberExercises(in: session)

        case .deleteSet(let exerciseID, let setID):
            guard let exercise = exercise(with: exerciseID),
                  let set = exercise.sets.first(where: { $0.id == setID }) else { return }
            exercise.sets.removeAll { $0.id == setID }
            context.delete(set)
            renumberSets(in: exercise)

        case .deleteSets(let exerciseID, let setIDs):
            guard let exercise = exercise(with: exerciseID) else { return }
            let ids = Swift.Set(setIDs)
            for set in exercise.sets where ids.contains(set.id) {
                context.delete(set)
            }
            exercise.sets.removeAll { ids.contains($0.id) }
            renumberSets(in: exercise)

        case .restoreExerciseValues(let exerciseID, let snapshot):
            guard let exercise = exercise(with: exerciseID) else { return }
            exercise.name = snapshot.name
            exercise.orderIndex = snapshot.orderIndex
            exercise.muscleGroups = snapshot.muscleGroups
            exercise.createdAt = snapshot.createdAt
            if let parentSession = exercise.session ?? session(containing: exercise) {
                renumberExercises(in: parentSession)
            }

        case .restoreSetValues(let setID, let snapshot):
            guard let set = set(with: setID) else { return }
            snapshot.apply(to: set)

        case .restoreSessionState(let sessionID, let statusRaw, let endedAt):
            guard let session = session(with: sessionID) else { return }
            session.statusRaw = statusRaw
            session.endedAt = endedAt
            if session.status == .reviewing {
                activeSession = nil
                reviewSession = session
            } else {
                activeSession = session
                reviewSession = nil
            }
        }
    }
}

private struct WorkoutUndoItem {
    var title: String
    var operation: UndoOperation
}

private enum UndoOperation {
    case restoreExercise(sessionID: UUID, snapshot: ExerciseSnapshot)
    case restoreSet(exerciseID: UUID, snapshot: SetSnapshot)
    case deleteExercise(sessionID: UUID, exerciseID: UUID)
    case deleteSet(exerciseID: UUID, setID: UUID)
    case deleteSets(exerciseID: UUID, setIDs: [UUID])
    case restoreExerciseValues(exerciseID: UUID, snapshot: ExerciseSnapshot)
    case restoreSetValues(setID: UUID, snapshot: SetSnapshot)
    case restoreSessionState(sessionID: UUID, statusRaw: String, endedAt: Date?)
}

private struct ExerciseSnapshot {
    var id: UUID
    var name: String
    var orderIndex: Int
    var muscleGroups: [String]
    var createdAt: Date
    var sets: [SetSnapshot]

    init(_ exercise: WorkoutExercise) {
        self.id = exercise.id
        self.name = exercise.name
        self.orderIndex = exercise.orderIndex
        self.muscleGroups = exercise.muscleGroups
        self.createdAt = exercise.createdAt
        self.sets = exercise.sets
            .sorted { $0.orderIndex < $1.orderIndex }
            .map(SetSnapshot.init)
    }

    func makeExercise() -> WorkoutExercise {
        WorkoutExercise(
            id: id,
            name: name,
            orderIndex: orderIndex,
            muscleGroups: muscleGroups,
            createdAt: createdAt,
            sets: sets.map { $0.makeSet() }
        )
    }
}

private struct SetSnapshot {
    var id: UUID
    var orderIndex: Int
    var reps: Int?
    var weight: Double?
    var weightUnit: String
    var durationSeconds: Int?
    var distance: Double?
    var rpe: Double?
    var notes: String
    var createdAt: Date

    init(_ set: WorkoutSet) {
        self.id = set.id
        self.orderIndex = set.orderIndex
        self.reps = set.reps
        self.weight = set.weight
        self.weightUnit = set.weightUnit
        self.durationSeconds = set.durationSeconds
        self.distance = set.distance
        self.rpe = set.rpe
        self.notes = set.notes
        self.createdAt = set.createdAt
    }

    func makeSet() -> WorkoutSet {
        WorkoutSet(
            id: id,
            orderIndex: orderIndex,
            reps: reps,
            weight: weight,
            weightUnit: weightUnit,
            durationSeconds: durationSeconds,
            distance: distance,
            rpe: rpe,
            notes: notes,
            createdAt: createdAt
        )
    }

    func apply(to set: WorkoutSet) {
        set.orderIndex = orderIndex
        set.reps = reps
        set.weight = weight
        set.weightUnit = weightUnit
        set.durationSeconds = durationSeconds
        set.distance = distance
        set.rpe = rpe
        set.notes = notes
        set.createdAt = createdAt
    }
}
