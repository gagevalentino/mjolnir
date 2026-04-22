import Foundation

enum MuscleGroup: String, CaseIterable, Identifiable {
    case traps
    case delts
    case biceps
    case triceps
    case forearms
    case chest
    case abs
    case quads
    case hamstrings
    case glutes
    case calves
    case heart

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum ExercisePRKind: String, CaseIterable, Hashable {
    case weight
    case volume

    var label: String {
        switch self {
        case .weight:
            return "Weight PR"
        case .volume:
            return "Volume PR"
        }
    }

    var shortLabel: String {
        switch self {
        case .weight:
            return "WT PR"
        case .volume:
            return "VOL PR"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .weight:
            return "Weight personal record"
        case .volume:
            return "Volume personal record"
        }
    }
}

struct ExerciseVolumeAnalytics: Identifiable {
    let exerciseName: String
    let sevenDayVolume: Double
    let thirtyDayVolume: Double
    let allTimeVolume: Double
    let weightPR: Double?
    let setVolumePR: Double

    var id: String {
        exerciseName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }
}

struct ExercisePRSnapshot {
    let weight: Double
    let volume: Double
}

struct ReadinessCalculator {
    /// Simple MVP rule:
    /// trained today = red, 72+ hours since trained = green, in between = gradient.
    static func readiness(for group: MuscleGroup, sessions: [WorkoutSession], now: Date = .now) -> Double {
        guard let lastDate = lastTrainedDate(for: group, sessions: sessions) else {
            return 1
        }

        let hours = now.timeIntervalSince(lastDate) / 3_600
        return min(max(hours / 72, 0), 1)
    }

    /// Cardio gets its own readiness score because a hard 45 minute run should
    /// suppress readiness longer than a light 10 minute warmup. This is still
    /// intentionally simple: recency matters most, duration and RPE stretch
    /// the recovery window.
    static func cardiovascularReadiness(sessions: [WorkoutSession], now: Date = .now) -> Double {
        guard let latest = latestCardioStress(in: sessions) else {
            return 1
        }

        let hoursSince = now.timeIntervalSince(latest.date) / 3_600
        let durationFactor = min(latest.durationMinutes / 45, 1)
        let intensityFactor = min(max(latest.rpe / 10, 0), 1)
        let stress = max(0.2, (durationFactor * 0.6) + (intensityFactor * 0.4))
        let recoveryHours = 24 + (stress * 72)

        return min(max(hoursSince / recoveryHours, 0), 1)
    }

    static func inferMuscleGroups(for exerciseName: String) -> [MuscleGroup] {
        let name = exerciseName.lowercased()
        var groups = Set<MuscleGroup>()

        if name.contains("shrug") || name.contains("rack pull") { groups.insert(.traps) }
        if name.contains("shoulder") || name.contains("overhead") || name.contains("lateral") || name.contains("delts") { groups.insert(.delts) }
        if name.contains("curl") || name.contains("chin") { groups.insert(.biceps) }
        if name.contains("tricep") || name.contains("skull") || name.contains("dip") || name.contains("close grip") { groups.insert(.triceps) }
        if name.contains("farmer") || name.contains("wrist") || name.contains("grip") { groups.insert(.forearms) }
        if name.contains("bench") || name.contains("pushup") || name.contains("push-up") || name.contains("fly") || name.contains("pec") { groups.insert(.chest) }
        if name.contains("crunch") || name.contains("plank") || name.contains("situp") || name.contains("sit-up") || name.contains("leg raise") { groups.insert(.abs) }
        if name.contains("squat") || name.contains("lunge") || name.contains("leg press") || name.contains("extension") { groups.insert(.quads) }
        if name.contains("deadlift") || name.contains("rdl") || name.contains("leg curl") || name.contains("good morning") { groups.insert(.hamstrings) }
        if name.contains("hip thrust") || name.contains("glute") || name.contains("bridge") { groups.insert(.glutes) }
        if name.contains("calf") { groups.insert(.calves) }
        if name.contains("run") || name.contains("bike") || name.contains("row") || name.contains("stair") || name.contains("cardio") { groups.insert(.heart) }

        if groups.isEmpty {
            // Reasonable default: unknown freestyle lifts are tracked, but do not poison readiness.
            return []
        }

        return Array(groups).sorted { $0.rawValue < $1.rawValue }
    }

    static func setVolume(_ set: WorkoutSet) -> Double {
        guard
            let reps = set.reps,
            let weight = set.weight,
            reps > 0,
            weight > 0
        else {
            return 0
        }

        return Double(reps) * weight
    }

    static func exerciseVolume(_ exercise: WorkoutExercise) -> Double {
        exercise.sets.reduce(0) { partial, set in
            partial + setVolume(set)
        }
    }

    static func muscleGroupVolume(
        for group: MuscleGroup,
        sessions: [WorkoutSession],
        withinDays days: Int? = nil,
        now: Date = .now
    ) -> Double {
        let cutoffDate = days.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: now) }

        return completedSessions(from: sessions).reduce(0) { partial, session in
            let sessionDate = session.endedAt ?? session.startedAt
            if let cutoffDate, sessionDate < cutoffDate {
                return partial
            }

            let matchingVolume = session.exercises
                .filter { exerciseTargets($0, muscleGroup: group) }
                .reduce(0) { subtotal, exercise in
                    subtotal + exerciseVolume(exercise)
                }

            return partial + matchingVolume
        }
    }

    static func bestWeight(forExerciseNamed exerciseName: String, sessions: [WorkoutSession]) -> Double? {
        bestWeight(forExerciseNamed: exerciseName, sessions: sessions, filteredTo: nil)
    }

    static func bestSetVolume(forExerciseNamed exerciseName: String, sessions: [WorkoutSession]) -> Double? {
        bestSetVolume(forExerciseNamed: exerciseName, sessions: sessions, filteredTo: nil)
    }

    static func exerciseAnalytics(
        for muscleGroup: MuscleGroup,
        sessions: [WorkoutSession],
        now: Date = .now
    ) -> [ExerciseVolumeAnalytics] {
        let cutoff7 = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? .distantPast
        let cutoff30 = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? .distantPast

        var buckets: [String: ExerciseAnalyticsAccumulator] = [:]

        for session in completedSessions(from: sessions) {
            let sessionDate = session.endedAt ?? session.startedAt

            for exercise in session.exercises where exerciseTargets(exercise, muscleGroup: muscleGroup) {
                let key = normalizedExerciseName(exercise.name)
                guard !key.isEmpty else { continue }

                var bucket = buckets[key] ?? ExerciseAnalyticsAccumulator(exerciseName: exercise.name)
                let volume = exerciseVolume(exercise)
                bucket.allTimeVolume += volume
                if sessionDate >= cutoff30 { bucket.thirtyDayVolume += volume }
                if sessionDate >= cutoff7 { bucket.sevenDayVolume += volume }

                if let bestWeightInExercise = exercise.sets.compactMap(\.weight).filter({ $0 > 0 }).max() {
                    bucket.weightPR = max(bucket.weightPR ?? 0, bestWeightInExercise)
                }

                let bestSetVolumeInExercise = exercise.sets.map(setVolume).max() ?? 0
                bucket.setVolumePR = max(bucket.setVolumePR, bestSetVolumeInExercise)
                buckets[key] = bucket
            }
        }

        return buckets.values
            .map { bucket in
                ExerciseVolumeAnalytics(
                    exerciseName: bucket.exerciseName,
                    sevenDayVolume: bucket.sevenDayVolume,
                    thirtyDayVolume: bucket.thirtyDayVolume,
                    allTimeVolume: bucket.allTimeVolume,
                    weightPR: bucket.weightPR,
                    setVolumePR: bucket.setVolumePR
                )
            }
            .sorted { lhs, rhs in
                if lhs.allTimeVolume == rhs.allTimeVolume {
                    return lhs.exerciseName.localizedCaseInsensitiveCompare(rhs.exerciseName) == .orderedAscending
                }
                return lhs.allTimeVolume > rhs.allTimeVolume
            }
    }

    static func evaluatePRKinds(
        for exercise: WorkoutExercise,
        in session: WorkoutSession,
        sessions: [WorkoutSession]
    ) -> Set<ExercisePRKind> {
        let currentWeightPR = exercise.sets.compactMap(\.weight).filter { $0 > 0 }.max() ?? 0
        let currentSetVolumePR = exercise.sets.map(setVolume).max() ?? 0
        if currentWeightPR <= 0 && currentSetVolumePR <= 0 {
            return []
        }

        let sessionDate = session.endedAt ?? session.startedAt
        let priorSessions = completedSessions(from: sessions).filter { candidate in
            candidate.id != session.id && (candidate.endedAt ?? candidate.startedAt) < sessionDate
        }

        var kinds: Set<ExercisePRKind> = []
        let priorWeightPR = bestWeight(forExerciseNamed: exercise.name, sessions: priorSessions)
        if currentWeightPR > 0 && (priorWeightPR == nil || currentWeightPR > priorWeightPR ?? 0) {
            kinds.insert(.weight)
        }

        let priorSetVolumePR = bestSetVolume(forExerciseNamed: exercise.name, sessions: priorSessions)
        if currentSetVolumePR > 0 && (priorSetVolumePR == nil || currentSetVolumePR > priorSetVolumePR ?? 0) {
            kinds.insert(.volume)
        }

        return kinds
    }

    static func prKindsForCompletedExercise(
        _ exercise: WorkoutExercise,
        session: WorkoutSession,
        sessions: [WorkoutSession]
    ) -> Set<ExercisePRKind> {
        guard session.status == .completed else {
            return []
        }

        return evaluatePRKinds(for: exercise, in: session, sessions: sessions)
    }

    static func prKindsForActiveExercise(
        _ exercise: WorkoutExercise,
        sessions: [WorkoutSession],
        excludingSessionID: UUID?
    ) -> Set<ExercisePRKind> {
        let currentWeight = exercise.sets.compactMap(\.weight).filter { $0 > 0 }.max() ?? 0
        let currentVolume = exercise.sets.map(setVolume).max() ?? 0
        guard currentWeight > 0 || currentVolume > 0 else {
            return []
        }

        let baseline = bestForExerciseName(
            exercise.name,
            sessions: sessions,
            before: nil,
            excludingSessionID: excludingSessionID
        )

        var kinds: Set<ExercisePRKind> = []
        if currentWeight > baseline.weight {
            kinds.insert(.weight)
        }
        if currentVolume > baseline.volume {
            kinds.insert(.volume)
        }
        return kinds
    }

    static func bestForExerciseName(
        _ exerciseName: String,
        sessions: [WorkoutSession],
        before: Date?,
        excludingSessionID: UUID?
    ) -> ExercisePRSnapshot {
        let key = normalizedExerciseName(exerciseName)
        guard !key.isEmpty else {
            return ExercisePRSnapshot(weight: 0, volume: 0)
        }

        var bestWeight: Double = 0
        var bestVolume: Double = 0

        for session in completedSessions(from: sessions) {
            if let excludingSessionID, session.id == excludingSessionID {
                continue
            }

            let sessionDate = session.endedAt ?? session.startedAt
            if let before, sessionDate >= before {
                continue
            }

            for exercise in session.exercises where normalizedExerciseName(exercise.name) == key {
                let weight = exercise.sets.compactMap(\.weight).filter { $0 > 0 }.max() ?? 0
                let volume = exercise.sets.map(setVolume).max() ?? 0
                bestWeight = max(bestWeight, weight)
                bestVolume = max(bestVolume, volume)
            }
        }

        return ExercisePRSnapshot(weight: bestWeight, volume: bestVolume)
    }

    private static func lastTrainedDate(for group: MuscleGroup, sessions: [WorkoutSession]) -> Date? {
        sessions
            .filter { $0.status == .completed }
            .flatMap { session in
                session.exercises
                    .filter { exerciseTargets($0, muscleGroup: group) }
                    .map { _ in session.endedAt ?? session.startedAt }
            }
            .max()
    }

    private static func latestCardioStress(in sessions: [WorkoutSession]) -> CardioStress? {
        sessions
            .filter { $0.status == .completed }
            .flatMap { session in
                session.exercises
                    .filter(isCardioExercise)
                    .map { exercise in
                        CardioStress(
                            date: session.endedAt ?? session.startedAt,
                            durationMinutes: cardioDurationMinutes(for: exercise),
                            rpe: cardioRPE(for: exercise)
                        )
                    }
            }
            .max { $0.date < $1.date }
    }

    private static func isCardioExercise(_ exercise: WorkoutExercise) -> Bool {
        if exerciseTargets(exercise, muscleGroup: .heart) {
            return true
        }

        return inferMuscleGroups(for: exercise.name).contains(.heart)
    }

    private static func cardioDurationMinutes(for exercise: WorkoutExercise) -> Double {
        let setDurations = exercise.sets.compactMap(\.durationSeconds)
        let totalSeconds = setDurations.reduce(0, +)
        if totalSeconds > 0 {
            return Double(totalSeconds) / 60
        }

        // If the user logs "run" without a duration, assume a short cardio bout
        // so the bar still moves without over-penalizing readiness.
        return 15
    }

    private static func cardioRPE(for exercise: WorkoutExercise) -> Double {
        let rpes = exercise.sets.compactMap(\.rpe)
        guard !rpes.isEmpty else {
            return 5
        }

        return rpes.reduce(0, +) / Double(rpes.count)
    }

    private static func completedSessions(from sessions: [WorkoutSession]) -> [WorkoutSession] {
        sessions.filter { $0.status == .completed }
    }

    private static func bestWeight(
        forExerciseNamed exerciseName: String,
        sessions: [WorkoutSession],
        filteredTo muscleGroup: MuscleGroup?
    ) -> Double? {
        let key = normalizedExerciseName(exerciseName)
        guard !key.isEmpty else { return nil }

        return completedSessions(from: sessions)
            .flatMap(\.exercises)
            .filter { exercise in
                guard normalizedExerciseName(exercise.name) == key else { return false }
                if let muscleGroup {
                    return exerciseTargets(exercise, muscleGroup: muscleGroup)
                }
                return true
            }
            .flatMap(\.sets)
            .compactMap(\.weight)
            .filter { $0 > 0 }
            .max()
    }

    private static func bestSetVolume(
        forExerciseNamed exerciseName: String,
        sessions: [WorkoutSession],
        filteredTo muscleGroup: MuscleGroup?
    ) -> Double? {
        let key = normalizedExerciseName(exerciseName)
        guard !key.isEmpty else { return nil }

        return completedSessions(from: sessions)
            .flatMap(\.exercises)
            .filter { exercise in
                guard normalizedExerciseName(exercise.name) == key else { return false }
                if let muscleGroup {
                    return exerciseTargets(exercise, muscleGroup: muscleGroup)
                }
                return true
            }
            .flatMap(\.sets)
            .map(setVolume)
            .filter { $0 > 0 }
            .max()
    }

    private static func normalizedExerciseName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func exerciseTargets(_ exercise: WorkoutExercise, muscleGroup: MuscleGroup) -> Bool {
        let explicitGroups = Set(
            exercise.muscleGroups.map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
        )

        if explicitGroups.contains(muscleGroup.rawValue) {
            return true
        }

        if explicitGroups.isEmpty {
            return inferMuscleGroups(for: exercise.name).contains(muscleGroup)
        }

        return false
    }
}

private struct CardioStress {
    let date: Date
    let durationMinutes: Double
    let rpe: Double
}

private struct ExerciseAnalyticsAccumulator {
    var exerciseName: String
    var sevenDayVolume: Double = 0
    var thirtyDayVolume: Double = 0
    var allTimeVolume: Double = 0
    var weightPR: Double?
    var setVolumePR: Double = 0
}
