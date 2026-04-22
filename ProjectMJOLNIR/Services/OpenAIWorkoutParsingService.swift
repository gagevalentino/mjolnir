import Foundation

enum OpenAIWorkoutParsingError: LocalizedError {
    case missingAPIKey
    case requestFailed(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "OpenAI parser is missing an API key. Add OPENAI_API_KEY to the Xcode scheme environment."
        case .requestFailed(let message):
            "OpenAI parser failed: \(message)"
        case .invalidResponse:
            "OpenAI parser returned a response the app could not read."
        }
    }
}

struct WorkoutParsingServiceFactory {
    static func makeDefault() -> WorkoutParsingService {
        if let service = OpenAIWorkoutParsingService.configuredFromRuntime() {
            return service
        }

        return RuleBasedWorkoutParsingService()
    }
}

/// OpenAI-backed parser for Gym Mode.
///
/// Beginner version:
/// - The app sends spoken text plus a tiny workout snapshot to OpenAI.
/// - OpenAI must answer with one strict JSON object matching `WorkoutActionBatch`.
/// - If the text is ambiguous, the parser returns `clarify` instead of making up workout data.
struct OpenAIWorkoutParsingService: WorkoutParsingService {
    private let apiKey: String
    private let model: String
    private let endpoint: URL
    private let urlSession: URLSession
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        apiKey: String,
        model: String = "gpt-5.4-mini",
        endpoint: URL = URL(string: "https://api.openai.com/v1/responses")!,
        urlSession: URLSession = .shared
    ) {
        self.apiKey = apiKey
        self.model = model
        self.endpoint = endpoint
        self.urlSession = urlSession

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        self.decoder = JSONDecoder()
    }

    static func configuredFromRuntime() -> OpenAIWorkoutParsingService? {
        guard let apiKey = RuntimeOpenAIConfiguration.value(named: "OPENAI_API_KEY", bundleKey: "OpenAIAPIKey") else {
            return nil
        }

        let model = RuntimeOpenAIConfiguration.value(
            named: "OPENAI_WORKOUT_PARSER_MODEL",
            bundleKey: "OpenAIWorkoutParserModel"
        ) ?? "gpt-5.4-mini"

        return OpenAIWorkoutParsingService(apiKey: apiKey, model: model)
    }

    func parse(transcript: String, sessionSnapshot: WorkoutSessionSnapshot) async throws -> WorkoutActionBatch {
        let trimmedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTranscript.isEmpty else {
            return clarifyBatch(offTaskParserReply)
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: requestBody(
            transcript: trimmedTranscript,
            sessionSnapshot: sessionSnapshot
        ))

        let (data, response) = try await urlSession.data(for: request)
        try throwIfNeeded(data: data, response: response)

        let rawBatch = try decodeBatch(from: data)
        return safeBatch(rawBatch, snapshot: sessionSnapshot)
    }

    private func requestBody(transcript: String, sessionSnapshot: WorkoutSessionSnapshot) throws -> [String: Any] {
        let snapshotData = try encoder.encode(sessionSnapshot)
        let snapshotJSON = String(data: snapshotData, encoding: .utf8) ?? "{}"

        return [
            "model": model,
            "reasoning": [
                "effort": "none"
            ],
            "input": [
                [
                    "role": "developer",
                    "content": developerInstructions
                ],
                [
                    "role": "user",
                    "content": """
                    Transcript:
                    \(transcript)

                    Current workout snapshot:
                    \(snapshotJSON)
                    """
                ]
            ],
            "text": [
                "verbosity": "low",
                "format": [
                    "type": "json_schema",
                    "name": "workout_action",
                    "strict": true,
                    "schema": workoutActionSchema
                ]
            ]
        ]
    }

    private var developerInstructions: String {
        """
        You parse short gym voice commands into safe workout action JSON.

        Supported actions:
        - add_exercise: add only an exercise name, no set data.
        - add_set: log a new set for a named exercise.
        - update_exercise: rename an existing exercise.
        - update_set: edit a specific set when the user names the exercise and/or set number.
        - update_last_set: edit the most recent set only when the user clearly says update, change, correct, or fix the last set.
        - delete_exercise: delete a named exercise from the current workout.
        - delete_set: delete the last set, or a specific named exercise set.
        - finish_workout: only when the user explicitly says the workout is done.
        - clarify: ask one short question when any required detail is missing or ambiguous.

        Safety rules:
        - Return clarify instead of guessing.
        - If the transcript is off-topic, empty, or contains no recognizable exercise/workout command, return clarify with clarification_question exactly "\(offTaskParserReply)".
        - Use normal short clarification questions only when the transcript is clearly about a workout but is missing a required detail.
        - Do not invent an exercise name.
        - Return one top-level object with an actions array.
        - Each action object must include action, exercise_name, new_exercise_name, set_number, set, repeat_count, confidence, and clarification_question.
        - Set keys must be reps, weight, unit, rpe, and duration_seconds.
        - If weight is present, set.unit must be lb or kg. If the unit is not clear, clarify.
        - For phrases like "5 sets of squats, 225 pounds each", return one add_set action with repeat_count 5.
        - Use the last exercise only when the transcript clearly implies continuing it, such as "same again", "another set", or set numbers with no new exercise name.
        - Use update_exercise only for rename/edit-exercise commands, with exercise_name as the current name and new_exercise_name as the replacement.
        - Use update_set for targeted set edits, with set_number as a 1-based number when the user says one.
        - Use delete_set only when the target set is clear. If it is not clear, return clarify.
        - Confidence must be a number from 0 to 1.
        - Never return unsupported actions or extra JSON keys.
        - Unknown optional fields must be null.
        """
    }

    private var workoutActionSchema: [String: Any] {
        [
            "type": "object",
            "additionalProperties": false,
            "required": ["actions"],
            "properties": [
                "actions": [
                    "type": "array",
                    "minItems": 1,
                    "maxItems": 20,
                    "items": workoutActionItemSchema
                ]
            ]
        ]
    }

    private var workoutActionItemSchema: [String: Any] {
        [
            "type": "object",
            "additionalProperties": false,
            "required": [
                "action",
                "exercise_name",
                "new_exercise_name",
                "set_number",
                "set",
                "repeat_count",
                "confidence",
                "clarification_question"
            ],
            "properties": [
                "action": [
                    "type": "string",
                    "enum": [
                        "add_set",
                        "add_exercise",
                        "update_exercise",
                        "update_set",
                        "update_last_set",
                        "delete_exercise",
                        "delete_set",
                        "finish_workout",
                        "clarify"
                    ]
                ],
                "exercise_name": nullableString,
                "new_exercise_name": nullableString,
                "set_number": nullableInteger(minimum: 1, maximum: 500),
                "set": nullableSetSchema,
                "repeat_count": nullableInteger(minimum: 1, maximum: 20),
                "confidence": [
                    "type": "number",
                    "minimum": 0,
                    "maximum": 1
                ],
                "clarification_question": nullableString
            ]
        ]
    }

    private var nullableSetSchema: [String: Any] {
        [
            "type": ["object", "null"],
            "additionalProperties": false,
            "required": [
                "reps",
                "weight",
                "unit",
                "rpe",
                "duration_seconds"
            ],
            "properties": [
                "reps": [
                    "type": ["integer", "null"],
                    "minimum": 1,
                    "maximum": 500
                ],
                "weight": [
                    "type": ["number", "null"],
                    "minimum": 0,
                    "maximum": 2000
                ],
                "unit": [
                    "type": ["string", "null"],
                    "enum": ["lb", "kg", NSNull()]
                ],
                "rpe": [
                    "type": ["number", "null"],
                    "minimum": 1,
                    "maximum": 10
                ],
                "duration_seconds": [
                    "type": ["integer", "null"],
                    "minimum": 1,
                    "maximum": 86400
                ]
            ]
        ]
    }

    private var nullableString: [String: Any] {
        [
            "type": ["string", "null"]
        ]
    }

    private func nullableInteger(minimum: Int, maximum: Int) -> [String: Any] {
        [
            "type": ["integer", "null"],
            "minimum": minimum,
            "maximum": maximum
        ]
    }

    private func throwIfNeeded(data: Data, response: URLResponse) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OpenAIWorkoutParsingError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let apiError = try? decoder.decode(OpenAIErrorEnvelope.self, from: data)
            let message = apiError?.error.message ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            throw OpenAIWorkoutParsingError.requestFailed(message)
        }
    }

    private func decodeBatch(from data: Data) throws -> WorkoutActionBatch {
        let response = try decoder.decode(OpenAIResponsesEnvelope.self, from: data)
        let outputText = response.output
            .flatMap { $0.content ?? [] }
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !outputText.isEmpty, let payloadData = outputText.data(using: .utf8) else {
            return clarifyBatch("I could not read that. What exercise and set should I log?")
        }

        do {
            return try decoder.decode(WorkoutActionBatch.self, from: payloadData)
        } catch {
            if let legacyPayload = try? decoder.decode(WorkoutActionPayload.self, from: payloadData) {
                return .single(legacyPayload)
            }

            return clarifyBatch("I could not safely parse that. Can you say the exercise and set again?")
        }
    }

    private func safeBatch(_ batch: WorkoutActionBatch, snapshot: WorkoutSessionSnapshot) -> WorkoutActionBatch {
        guard !batch.actions.isEmpty, batch.actions.count <= 20 else {
            return clarifyBatch("That command changed too much at once. Can you say one smaller update?")
        }

        var safeActions: [WorkoutActionPayload] = []
        for payload in batch.actions {
            let safePayload = safePayload(payload, snapshot: snapshot)
            if safePayload.action == .clarify {
                return .single(safePayload)
            }
            safeActions.append(safePayload)
        }

        return WorkoutActionBatch(actions: safeActions)
    }

    private func safePayload(_ payload: WorkoutActionPayload, snapshot: WorkoutSessionSnapshot) -> WorkoutActionPayload {
        if payload.action != .clarify, payload.confidence < 0.7 {
            return clarify("I am not confident enough to log that. Can you repeat it with exercise, reps, weight, and unit?")
        }

        switch payload.action {
        case .addExercise:
            guard hasText(payload.exerciseName) else {
                return clarify("What exercise should I add?")
            }

        case .addSet:
            guard hasText(payload.exerciseName) else {
                return clarify("What exercise should I log this set under?")
            }
            guard hasSetDetails(payload.set) else {
                return clarify("How many reps, what weight and unit, or how long was the set?")
            }
            if payload.set?.weight != nil, !isValidWeightUnit(payload.set?.unit) {
                return clarify("Was that weight in pounds or kilograms?")
            }

        case .updateExercise:
            guard hasText(payload.exerciseName) else {
                return clarify("Which exercise should I rename?")
            }
            guard hasText(payload.newExerciseName) else {
                return clarify("What should I rename it to?")
            }

        case .updateSet:
            guard hasSetDetails(payload.set) else {
                return clarify("What should I change on that set?")
            }
            if payload.set?.weight != nil, !isValidWeightUnit(payload.set?.unit) {
                return clarify("Was that weight in pounds or kilograms?")
            }

        case .updateLastSet:
            guard snapshot.lastSetDescription != nil else {
                return clarify("There is no previous set yet. What exercise should I log?")
            }
            guard hasSetDetails(payload.set) else {
                return clarify("What should I change on the last set?")
            }
            if payload.set?.weight != nil, !isValidWeightUnit(payload.set?.unit) {
                return clarify("Was that weight in pounds or kilograms?")
            }

        case .deleteExercise:
            guard hasText(payload.exerciseName) else {
                return clarify("Which exercise should I delete?")
            }

        case .deleteSet:
            if payload.exerciseName == nil, payload.setNumber == nil, snapshot.lastSetDescription == nil {
                return clarify("Which set should I delete?")
            }

        case .finishWorkout:
            break

        case .clarify:
            guard hasText(payload.clarificationQuestion) else {
                return clarify("What exercise and set should I log?")
            }
        }

        return payload
    }

    private func hasSetDetails(_ set: WorkoutSetPayload?) -> Bool {
        set?.hasDetails == true
    }

    private func isValidWeightUnit(_ unit: String?) -> Bool {
        unit == "lb" || unit == "kg"
    }

    private func hasText(_ value: String?) -> Bool {
        value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }

    private func clarify(_ question: String) -> WorkoutActionPayload {
        WorkoutActionPayload(action: .clarify, confidence: 0.2, clarificationQuestion: question)
    }

    private func clarifyBatch(_ question: String) -> WorkoutActionBatch {
        .single(clarify(question))
    }
}

private struct RuntimeOpenAIConfiguration {
    static func value(named environmentName: String, bundleKey: String) -> String? {
        if let environmentValue = sanitized(ProcessInfo.processInfo.environment[environmentName]) {
            return environmentValue
        }

        if let bundleValue = sanitized(Bundle.main.object(forInfoDictionaryKey: bundleKey) as? String) {
            return bundleValue
        }

        return nil
    }

    private static func sanitized(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }

        guard !trimmed.hasPrefix("$("), !trimmed.hasSuffix("_HERE") else {
            return nil
        }

        return trimmed
    }
}

private struct OpenAIResponsesEnvelope: Decodable {
    var output: [OpenAIOutputItem]
}

private struct OpenAIOutputItem: Decodable {
    var content: [OpenAIOutputContent]?
}

private struct OpenAIOutputContent: Decodable {
    var text: String?
}

private struct OpenAIErrorEnvelope: Decodable {
    var error: OpenAIAPIError
}

private struct OpenAIAPIError: Decodable {
    var message: String
}
