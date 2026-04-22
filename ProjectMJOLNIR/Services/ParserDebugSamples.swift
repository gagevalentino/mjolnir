import Foundation

/// Local parser checks for Gym Mode.
///
/// This is intentionally small and boring: each sample transcript has one
/// expected parser action. That gives us a quick smoke test inside the app
/// without needing a full XCTest target yet.
struct ParserDebugSample: Identifiable {
    let id: String
    let title: String
    let transcript: String
    let expected: ParserDebugExpectation
    let makeSession: () -> WorkoutSession
}

struct ParserDebugExpectation {
    let action: WorkoutActionKind
    let exerciseName: String?
    let reps: Int?
    let weight: Double?
    let unit: String?
    let durationSeconds: Int?
    let repeatCount: Int?
    let clarificationQuestionContains: String?

    init(
        action: WorkoutActionKind,
        exerciseName: String? = nil,
        reps: Int? = nil,
        weight: Double? = nil,
        unit: String? = nil,
        durationSeconds: Int? = nil,
        repeatCount: Int? = nil,
        clarificationQuestionContains: String? = nil
    ) {
        self.action = action
        self.exerciseName = exerciseName
        self.reps = reps
        self.weight = weight
        self.unit = unit
        self.durationSeconds = durationSeconds
        self.repeatCount = repeatCount
        self.clarificationQuestionContains = clarificationQuestionContains
    }

    func mismatches(for payload: WorkoutActionPayload) -> [String] {
        var failures: [String] = []

        if payload.action != action {
            failures.append("action expected \(action.rawValue), got \(payload.action.rawValue)")
        }

        if let exerciseName, payload.exerciseName?.caseInsensitiveCompare(exerciseName) != .orderedSame {
            failures.append("exercise expected \(exerciseName), got \(payload.exerciseName ?? "nil")")
        }

        if let reps, payload.set?.reps != reps {
            failures.append("reps expected \(reps), got \(payload.set?.reps.map(String.init) ?? "nil")")
        }

        if let weight, abs((payload.set?.weight ?? -1) - weight) > 0.001 {
            failures.append("weight expected \(weight.clean), got \(payload.set?.weight?.clean ?? "nil")")
        }

        if let unit, payload.set?.unit != unit {
            failures.append("unit expected \(unit), got \(payload.set?.unit ?? "nil")")
        }

        if let durationSeconds, payload.set?.durationSeconds != durationSeconds {
            failures.append("duration expected \(durationSeconds)s, got \(payload.set?.durationSeconds.map(String.init) ?? "nil")")
        }

        if let repeatCount, payload.repeatCount != repeatCount {
            failures.append("repeat count expected \(repeatCount), got \(payload.repeatCount.map(String.init) ?? "nil")")
        }

        if let clarificationQuestionContains {
            let question = payload.clarificationQuestion ?? ""
            if question.range(of: clarificationQuestionContains, options: .caseInsensitive) == nil {
                failures.append("clarification expected to mention \(clarificationQuestionContains), got \(question.isEmpty ? "nil" : question)")
            }
        }

        return failures
    }
}

struct ParserDebugResult: Identifiable {
    let id: String
    let sample: ParserDebugSample
    let payload: WorkoutActionPayload?
    let failures: [String]

    var passed: Bool {
        failures.isEmpty
    }
}

enum ParserDebugSamples {
    static let samples: [ParserDebugSample] = [
        ParserDebugSample(
            id: "add-reps-weight",
            title: "Add set with reps and weight",
            transcript: "bench press 185 pounds for 5 reps",
            expected: ParserDebugExpectation(
                action: .addSet,
                exerciseName: "Bench Press",
                reps: 5,
                weight: 185,
                unit: "lb"
            ),
            makeSession: emptySession
        ),
        ParserDebugSample(
            id: "repeat-sets",
            title: "Add repeated sets",
            transcript: "5 sets of squats 225 pounds each",
            expected: ParserDebugExpectation(
                action: .addSet,
                exerciseName: "Squats",
                weight: 225,
                unit: "lb",
                repeatCount: 5
            ),
            makeSession: emptySession
        ),
        ParserDebugSample(
            id: "update-last-set",
            title: "Update last set",
            transcript: "update last set to 4 reps at 190 pounds",
            expected: ParserDebugExpectation(
                action: .updateLastSet,
                reps: 4,
                weight: 190,
                unit: "lb"
            ),
            makeSession: sessionWithBenchSet
        ),
        ParserDebugSample(
            id: "delete-set",
            title: "Delete last set",
            transcript: "delete last set",
            expected: ParserDebugExpectation(action: .deleteSet),
            makeSession: sessionWithBenchSet
        ),
        ParserDebugSample(
            id: "finish-workout",
            title: "Finish workout",
            transcript: "finish workout",
            expected: ParserDebugExpectation(action: .finishWorkout),
            makeSession: sessionWithBenchSet
        ),
        ParserDebugSample(
            id: "ambiguous-clarify",
            title: "Ambiguous phrase asks for clarification",
            transcript: "I did 10",
            expected: ParserDebugExpectation(
                action: .clarify,
                clarificationQuestionContains: offTaskParserReply
            ),
            makeSession: emptySession
        ),
        ParserDebugSample(
            id: "cardio-duration",
            title: "Cardio duration phrase",
            transcript: "treadmill for 20 minutes",
            expected: ParserDebugExpectation(
                action: .addSet,
                exerciseName: "Treadmill",
                durationSeconds: 1_200
            ),
            makeSession: emptySession
        ),
        ParserDebugSample(
            id: "common-gym-phrasing",
            title: "Weird but common gym phrasing",
            transcript: "hit squat 225 by 5",
            expected: ParserDebugExpectation(
                action: .addSet,
                exerciseName: "Squat",
                reps: 5,
                weight: 225,
                unit: "lb"
            ),
            makeSession: emptySession
        )
    ]

    static var sampleTranscripts: [String] {
        samples.map(\.transcript)
    }

    @MainActor
    static func run(using parser: WorkoutParsingService = RuleBasedWorkoutParsingService()) async -> [ParserDebugResult] {
        var results: [ParserDebugResult] = []

        for sample in samples {
            let session = sample.makeSession()
            let snapshot = WorkoutSessionSnapshot(session: session)

            do {
                let batch = try await parser.parse(transcript: sample.transcript, sessionSnapshot: snapshot)
                let payload = batch.actions.first ?? WorkoutActionPayload(
                    action: .clarify,
                    confidence: 0,
                    clarificationQuestion: "No parser action returned."
                )
                var failures = sample.expected.mismatches(for: payload)

                do {
                    try WorkoutActionValidator.validate(batch, against: session)
                } catch {
                    failures.append("validator rejected payload: \(error.localizedDescription)")
                }

                results.append(ParserDebugResult(id: sample.id, sample: sample, payload: payload, failures: failures))
            } catch {
                results.append(ParserDebugResult(id: sample.id, sample: sample, payload: nil, failures: ["parser threw error: \(error.localizedDescription)"]))
            }
        }

        return results
    }

    private static func emptySession() -> WorkoutSession {
        WorkoutSession(startedAt: Date(timeIntervalSince1970: 0), title: "Parser Debug")
    }

    private static func sessionWithBenchSet() -> WorkoutSession {
        let set = WorkoutSet(orderIndex: 0, reps: 5, weight: 185, weightUnit: "lb")
        let exercise = WorkoutExercise(name: "Bench Press", orderIndex: 0, muscleGroups: ["chest"], sets: [set])
        return WorkoutSession(
            startedAt: Date(timeIntervalSince1970: 0),
            title: "Parser Debug",
            exercises: [exercise]
        )
    }
}

extension WorkoutActionPayload {
    var parserDebugSummary: String {
        var pieces = [action.rawValue]

        if let exerciseName {
            pieces.append(exerciseName)
        }

        if let set {
            var setPieces: [String] = []
            if let reps = set.reps {
                setPieces.append("\(reps) reps")
            }
            if let weight = set.weight {
                setPieces.append("\(weight.clean) \(set.unit ?? "lb")")
            }
            if let durationSeconds = set.durationSeconds {
                setPieces.append("\(durationSeconds)s")
            }
            if let rpe = set.rpe {
                setPieces.append("RPE \(rpe.clean)")
            }
            if !setPieces.isEmpty {
                pieces.append(setPieces.joined(separator: ", "))
            }
        }

        if let clarificationQuestion {
            pieces.append(clarificationQuestion)
        }

        return pieces.joined(separator: " | ")
    }
}
