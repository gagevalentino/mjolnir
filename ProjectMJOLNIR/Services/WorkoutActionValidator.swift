import Foundation

enum WorkoutActionValidationError: LocalizedError {
    case emptyBatch
    case tooManyActions
    case emptyExerciseName
    case missingExercise
    case missingSet
    case ambiguousSetTarget
    case missingLastSet
    case invalidReps
    case invalidWeight
    case invalidWeightUnit
    case invalidDuration
    case invalidRPE
    case missingSetDetails
    case missingEditDetails
    case invalidRepeatCount
    case invalidConfidence
    case missingClarificationQuestion
    case unsupportedAction

    var errorDescription: String? {
        switch self {
        case .emptyBatch:
            "I did not receive any workout action to apply."
        case .tooManyActions:
            "That command tried to change too much at once. Break it into a smaller voice command."
        case .emptyExerciseName:
            "I need an exercise name before I can log that."
        case .missingExercise:
            "I could not find that exercise in the current workout."
        case .missingSet:
            "I could not find that set in the current workout."
        case .ambiguousSetTarget:
            "Which set should I change or delete?"
        case .missingLastSet:
            "There is no previous set to update yet."
        case .invalidReps:
            "Rep count looks invalid. Use a number between 1 and 500."
        case .invalidWeight:
            "Weight looks invalid. Use a number between 0 and 2,000."
        case .invalidWeightUnit:
            "Weight unit must be lb or kg."
        case .invalidDuration:
            "Duration looks invalid. Use a positive number of seconds."
        case .invalidRPE:
            "RPE must be between 1 and 10."
        case .missingSetDetails:
            "I need reps, weight, duration, or RPE before I can log that set."
        case .missingEditDetails:
            "I need the new value before I can edit that."
        case .invalidRepeatCount:
            "Set repeat count must be between 1 and 20."
        case .invalidConfidence:
            "Parser confidence must be between 0 and 1."
        case .missingClarificationQuestion:
            "I need a clarification question before asking for more detail."
        case .unsupportedAction:
            "That action is not supported by this MVP yet."
        }
    }
}

struct WorkoutActionValidator {
    static func validate(_ batch: WorkoutActionBatch, against session: WorkoutSession) throws {
        guard !batch.actions.isEmpty else {
            throw WorkoutActionValidationError.emptyBatch
        }

        guard batch.actions.count <= 20 else {
            throw WorkoutActionValidationError.tooManyActions
        }

        for payload in batch.actions {
            try validate(payload, against: session)
        }
    }

    static func validate(_ payload: WorkoutActionPayload, against session: WorkoutSession) throws {
        try validateConfidence(payload.confidence)
        try validateRepeatCount(payload.repeatCount)

        switch payload.action {
        case .addExercise:
            try validateExerciseName(payload.exerciseName)

        case .addSet:
            try validateExerciseName(payload.exerciseName)
            try validateSetDetails(payload.set)

        case .updateExercise:
            try validateExerciseName(payload.exerciseName)
            try validateExerciseName(payload.newExerciseName)
            guard exercise(named: payload.exerciseName, in: session) != nil else {
                throw WorkoutActionValidationError.missingExercise
            }

        case .updateSet:
            try validateSetDetails(payload.set)
            _ = try targetSet(for: payload, in: session)

        case .updateLastSet:
            let lastExercise = session.exercises.sorted { $0.orderIndex < $1.orderIndex }.last
            let hasLastSet = lastExercise?.sets.isEmpty == false
            guard hasLastSet else { throw WorkoutActionValidationError.missingLastSet }
            try validateSetDetails(payload.set)

        case .deleteExercise:
            try validateExerciseName(payload.exerciseName)
            guard exercise(named: payload.exerciseName, in: session) != nil else {
                throw WorkoutActionValidationError.missingExercise
            }

        case .deleteSet:
            _ = try targetSet(for: payload, in: session)

        case .finishWorkout:
            break

        case .clarify:
            try validateClarificationQuestion(payload.clarificationQuestion)
        }
    }

    static func targetSet(for payload: WorkoutActionPayload, in session: WorkoutSession) throws -> WorkoutSet {
        if let exerciseName = payload.exerciseName,
           let exercise = exercise(named: exerciseName, in: session) {
            return try set(number: payload.setNumber, in: exercise)
        }

        if let exerciseName = payload.exerciseName,
           exercise(named: exerciseName, in: session) == nil {
            throw WorkoutActionValidationError.missingExercise
        }

        let orderedExercises = session.exercises.sorted { $0.orderIndex < $1.orderIndex }
        let allSets = orderedExercises.flatMap { exercise in
            exercise.sets.sorted { $0.orderIndex < $1.orderIndex }
        }

        guard !allSets.isEmpty else {
            throw WorkoutActionValidationError.missingLastSet
        }

        if let setNumber = payload.setNumber {
            let matchingSets = orderedExercises
                .flatMap(\.sets)
                .filter { $0.orderIndex + 1 == setNumber }

            if matchingSets.count == 1, let match = matchingSets.first {
                return match
            }

            throw matchingSets.isEmpty
                ? WorkoutActionValidationError.missingSet
                : WorkoutActionValidationError.ambiguousSetTarget
        }

        guard allSets.count == 1 || payload.action == .deleteSet || payload.action == .updateSet else {
            throw WorkoutActionValidationError.ambiguousSetTarget
        }

        return allSets.last!
    }

    private static func validateExerciseName(_ name: String?) throws {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            throw WorkoutActionValidationError.emptyExerciseName
        }
    }

    private static func validateSetDetails(_ set: WorkoutSetPayload?) throws {
        guard let set, set.hasDetails else {
            throw WorkoutActionValidationError.missingSetDetails
        }

        try validateNumbers(set)
    }

    private static func validateNumbers(_ set: WorkoutSetPayload) throws {
        if let reps = set.reps, !(1...500).contains(reps) {
            throw WorkoutActionValidationError.invalidReps
        }

        if let weight = set.weight, weight < 0 || weight > 2_000 {
            throw WorkoutActionValidationError.invalidWeight
        }

        if set.weight != nil, set.unit != "lb", set.unit != "kg" {
            throw WorkoutActionValidationError.invalidWeightUnit
        }

        if let unit = set.unit, unit != "lb", unit != "kg" {
            throw WorkoutActionValidationError.invalidWeightUnit
        }

        if let durationSeconds = set.durationSeconds, durationSeconds <= 0 {
            throw WorkoutActionValidationError.invalidDuration
        }

        if let rpe = set.rpe, rpe < 1 || rpe > 10 {
            throw WorkoutActionValidationError.invalidRPE
        }
    }

    private static func validateConfidence(_ confidence: Double) throws {
        guard (0...1).contains(confidence) else {
            throw WorkoutActionValidationError.invalidConfidence
        }
    }

    private static func validateRepeatCount(_ repeatCount: Int?) throws {
        guard let repeatCount else { return }
        guard (1...20).contains(repeatCount) else {
            throw WorkoutActionValidationError.invalidRepeatCount
        }
    }

    private static func validateClarificationQuestion(_ question: String?) throws {
        guard question?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            throw WorkoutActionValidationError.missingClarificationQuestion
        }
    }

    private static func exercise(named rawName: String?, in session: WorkoutSession) -> WorkoutExercise? {
        guard let name = rawName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return nil
        }

        return session.exercises.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    private static func set(number rawNumber: Int?, in exercise: WorkoutExercise) throws -> WorkoutSet {
        let orderedSets = exercise.sets.sorted { $0.orderIndex < $1.orderIndex }
        guard !orderedSets.isEmpty else {
            throw WorkoutActionValidationError.missingSet
        }

        guard let rawNumber else {
            return orderedSets.last!
        }

        guard let set = orderedSets.first(where: { $0.orderIndex + 1 == rawNumber }) else {
            throw WorkoutActionValidationError.missingSet
        }

        return set
    }
}
