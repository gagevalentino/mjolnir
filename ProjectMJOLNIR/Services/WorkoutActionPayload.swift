import Foundation

enum WorkoutActionKind: String, Codable, CaseIterable {
    case addSet = "add_set"
    case addExercise = "add_exercise"
    case updateExercise = "update_exercise"
    case updateSet = "update_set"
    case updateLastSet = "update_last_set"
    case deleteExercise = "delete_exercise"
    case deleteSet = "delete_set"
    case finishWorkout = "finish_workout"
    case clarify
}

/// A single spoken sentence can mean more than one app action.
///
/// Example: "5 sets of squats, 225 pounds each" should become one action with
/// `repeatCount = 5`, and the session manager expands that into five local rows.
struct WorkoutActionBatch: Codable, Equatable {
    var actions: [WorkoutActionPayload]

    init(actions: [WorkoutActionPayload]) {
        self.actions = actions
    }

    static func single(_ payload: WorkoutActionPayload) -> WorkoutActionBatch {
        WorkoutActionBatch(actions: [payload])
    }
}

struct WorkoutActionPayload: Codable, Equatable {
    var action: WorkoutActionKind
    var exerciseName: String?
    var newExerciseName: String?
    var setNumber: Int?
    var set: WorkoutSetPayload?
    var repeatCount: Int?
    var confidence: Double
    var clarificationQuestion: String?

    init(
        action: WorkoutActionKind,
        exerciseName: String? = nil,
        newExerciseName: String? = nil,
        setNumber: Int? = nil,
        set: WorkoutSetPayload? = nil,
        repeatCount: Int? = nil,
        confidence: Double = 1,
        clarificationQuestion: String? = nil
    ) {
        self.action = action
        self.exerciseName = exerciseName
        self.newExerciseName = newExerciseName
        self.setNumber = setNumber
        self.set = set
        self.repeatCount = repeatCount
        self.confidence = confidence
        self.clarificationQuestion = clarificationQuestion
    }

    enum CodingKeys: String, CodingKey {
        case action
        case exerciseName = "exercise_name"
        case newExerciseName = "new_exercise_name"
        case setNumber = "set_number"
        case set
        case repeatCount = "repeat_count"
        case confidence
        case clarificationQuestion = "clarification_question"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.action = try container.decode(WorkoutActionKind.self, forKey: .action)
        self.exerciseName = try container.decodeIfPresent(String.self, forKey: .exerciseName)
        self.newExerciseName = try container.decodeIfPresent(String.self, forKey: .newExerciseName)
        self.setNumber = try container.decodeIfPresent(Int.self, forKey: .setNumber)
        self.set = try container.decodeIfPresent(WorkoutSetPayload.self, forKey: .set)
        self.repeatCount = try container.decodeIfPresent(Int.self, forKey: .repeatCount)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
        self.clarificationQuestion = try container.decodeIfPresent(String.self, forKey: .clarificationQuestion)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(action, forKey: .action)
        try container.encodeNullable(exerciseName, forKey: .exerciseName)
        try container.encodeNullable(newExerciseName, forKey: .newExerciseName)
        try container.encodeNullable(setNumber, forKey: .setNumber)
        try container.encodeNullable(set, forKey: .set)
        try container.encodeNullable(repeatCount, forKey: .repeatCount)
        try container.encode(confidence, forKey: .confidence)
        try container.encodeNullable(clarificationQuestion, forKey: .clarificationQuestion)
    }
}

/// One set's parsed training details.
///
/// This is nested under `WorkoutActionPayload.set` so the JSON stays easy to trust:
/// action metadata lives at the top, set data lives inside `set`.
struct WorkoutSetPayload: Codable, Equatable {
    var reps: Int?
    var weight: Double?
    var unit: String?
    var rpe: Double?
    var durationSeconds: Int?

    var hasDetails: Bool {
        reps != nil || weight != nil || rpe != nil || durationSeconds != nil
    }

    init(
        reps: Int? = nil,
        weight: Double? = nil,
        unit: String? = nil,
        rpe: Double? = nil,
        durationSeconds: Int? = nil
    ) {
        self.reps = reps
        self.weight = weight
        self.unit = unit
        self.rpe = rpe
        self.durationSeconds = durationSeconds
    }

    enum CodingKeys: String, CodingKey {
        case reps
        case weight
        case unit
        case rpe
        case durationSeconds = "duration_seconds"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.reps = try container.decodeIfPresent(Int.self, forKey: .reps)
        self.weight = try container.decodeIfPresent(Double.self, forKey: .weight)
        self.unit = try container.decodeIfPresent(String.self, forKey: .unit)
        self.rpe = try container.decodeIfPresent(Double.self, forKey: .rpe)
        self.durationSeconds = try container.decodeIfPresent(Int.self, forKey: .durationSeconds)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeNullable(reps, forKey: .reps)
        try container.encodeNullable(weight, forKey: .weight)
        try container.encodeNullable(unit, forKey: .unit)
        try container.encodeNullable(rpe, forKey: .rpe)
        try container.encodeNullable(durationSeconds, forKey: .durationSeconds)
    }
}

private extension KeyedEncodingContainer {
    mutating func encodeNullable<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let value {
            try encode(value, forKey: key)
        } else {
            try encodeNil(forKey: key)
        }
    }
}

struct WorkoutSessionSnapshot: Codable {
    var startedAt: Date
    var exerciseNames: [String]
    var lastExerciseName: String?
    var lastSetDescription: String?

    init(session: WorkoutSession) {
        let orderedExercises = session.exercises.sorted { $0.orderIndex < $1.orderIndex }
        self.startedAt = session.startedAt
        self.exerciseNames = orderedExercises.map(\.name)
        self.lastExerciseName = orderedExercises.last?.name

        if let lastSet = orderedExercises.last?.sets.sorted(by: { $0.orderIndex < $1.orderIndex }).last {
            var pieces: [String] = []
            if let reps = lastSet.reps {
                pieces.append("\(reps) reps")
            }
            if let weight = lastSet.weight {
                pieces.append("\(weight.clean) \(lastSet.weightUnit)")
            }
            self.lastSetDescription = pieces.isEmpty ? "Set \(lastSet.orderIndex + 1)" : pieces.joined(separator: " at ")
        } else {
            self.lastSetDescription = nil
        }
    }
}

extension Double {
    var clean: String {
        truncatingRemainder(dividingBy: 1) == 0 ? String(Int(self)) : String(format: "%.1f", self)
    }
}
