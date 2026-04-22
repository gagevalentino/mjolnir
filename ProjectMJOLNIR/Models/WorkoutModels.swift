import Foundation
import SwiftData

enum WorkoutSessionStatus: String, Codable, CaseIterable {
    case active
    case reviewing
    case completed
}

enum TranscriptEventStatus: String, Codable, CaseIterable {
    case captured
    case parsed
    case rejected
}

@Model
final class WorkoutSession {
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    var endedAt: Date?
    var statusRaw: String
    var title: String
    var notes: String
    var perceivedEffort: Double?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.session)
    var exercises: [WorkoutExercise]

    @Relationship(deleteRule: .cascade, inverse: \TranscriptEvent.session)
    var transcriptEvents: [TranscriptEvent]

    init(
        id: UUID = UUID(),
        startedAt: Date = .now,
        endedAt: Date? = nil,
        status: WorkoutSessionStatus = .active,
        title: String = "Workout",
        notes: String = "",
        perceivedEffort: Double? = nil,
        exercises: [WorkoutExercise] = [],
        transcriptEvents: [TranscriptEvent] = []
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.statusRaw = status.rawValue
        self.title = title
        self.notes = notes
        self.perceivedEffort = perceivedEffort
        self.exercises = exercises
        self.transcriptEvents = transcriptEvents
    }

    var status: WorkoutSessionStatus {
        get { WorkoutSessionStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }
}

@Model
final class WorkoutExercise {
    @Attribute(.unique) var id: UUID
    var name: String
    var orderIndex: Int
    var muscleGroups: [String]
    var createdAt: Date
    var session: WorkoutSession?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.exercise)
    var sets: [WorkoutSet]

    init(
        id: UUID = UUID(),
        name: String,
        orderIndex: Int,
        muscleGroups: [String] = [],
        createdAt: Date = .now,
        sets: [WorkoutSet] = []
    ) {
        self.id = id
        self.name = name
        self.orderIndex = orderIndex
        self.muscleGroups = muscleGroups
        self.createdAt = createdAt
        self.sets = sets
    }
}

@Model
final class WorkoutSet {
    @Attribute(.unique) var id: UUID
    var orderIndex: Int
    var reps: Int?
    var weight: Double?
    var weightUnit: String
    var durationSeconds: Int?
    var distance: Double?
    var rpe: Double?
    var notes: String
    var createdAt: Date
    var exercise: WorkoutExercise?

    init(
        id: UUID = UUID(),
        orderIndex: Int,
        reps: Int? = nil,
        weight: Double? = nil,
        weightUnit: String = "lb",
        durationSeconds: Int? = nil,
        distance: Double? = nil,
        rpe: Double? = nil,
        notes: String = "",
        createdAt: Date = .now
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.reps = reps
        self.weight = weight
        self.weightUnit = weightUnit
        self.durationSeconds = durationSeconds
        self.distance = distance
        self.rpe = rpe
        self.notes = notes
        self.createdAt = createdAt
    }
}

@Model
final class TranscriptEvent {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var rawText: String
    var parserStatusRaw: String
    var actionPayloadJSON: String
    var errorMessage: String?
    var session: WorkoutSession?

    init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        rawText: String,
        parserStatus: TranscriptEventStatus = .captured,
        actionPayloadJSON: String = "",
        errorMessage: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.rawText = rawText
        self.parserStatusRaw = parserStatus.rawValue
        self.actionPayloadJSON = actionPayloadJSON
        self.errorMessage = errorMessage
    }

    var parserStatus: TranscriptEventStatus {
        get { TranscriptEventStatus(rawValue: parserStatusRaw) ?? .captured }
        set { parserStatusRaw = newValue.rawValue }
    }
}
