import Foundation

protocol WorkoutParsingService {
    func parse(transcript: String, sessionSnapshot: WorkoutSessionSnapshot) async throws -> WorkoutActionBatch
}

let offTaskParserReply = "get back to work, chief"

/// MVP parser that behaves like the future OpenAI JSON layer:
/// transcript in, constrained `WorkoutActionPayload` out.
///
/// When OpenAI is added, keep this protocol and replace only this implementation.
struct RuleBasedWorkoutParsingService: WorkoutParsingService {
    func parse(transcript: String, sessionSnapshot: WorkoutSessionSnapshot) async throws -> WorkoutActionBatch {
        let normalized = transcript
            .lowercased()
            .replacingOccurrences(of: ",", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .collapsingWhitespace()

        if normalized.contains("finish workout")
            || normalized.contains("end workout")
            || normalized == "done"
            || normalized.contains("workout done") {
            return .single(WorkoutActionPayload(action: .finishWorkout, confidence: 0.98))
        }

        if normalized.contains("delete") || normalized.contains("remove") {
            if normalized.contains("set") {
                let exerciseName = normalized.contains("last set")
                    ? nil
                    : inferredExerciseName(from: normalized, snapshot: sessionSnapshot)?.capitalizedExerciseName
                return .single(WorkoutActionPayload(
                    action: .deleteSet,
                    exerciseName: exerciseName,
                    setNumber: setNumber(from: normalized),
                    confidence: 0.84
                ))
            }

            if let exerciseName = inferredExerciseName(from: normalized, snapshot: sessionSnapshot) {
                return .single(WorkoutActionPayload(
                    action: .deleteExercise,
                    exerciseName: exerciseName.capitalizedExerciseName,
                    confidence: 0.84
                ))
            }
        }

        let isUpdate = normalized.contains("update last")
            || normalized.contains("change last")
            || normalized.contains("correct last")
            || normalized.contains("edit last")

        let reps = firstInt(in: normalized, patterns: [
            #"(\d+)\s*reps"#,
            #"for\s*(\d+)"#,
            #"(?:x|by)\s*(\d+)"#
        ])

        let weight = firstDouble(in: normalized, patterns: [
            #"(\d+(?:\.\d+)?)\s*(?:lb|lbs|pounds)"#,
            #"(\d+(?:\.\d+)?)\s*(?:kg|kilos|kilograms)"#,
            #"(\d+(?:\.\d+)?)\s+for\s+\d+\s*reps"#,
            #"(\d+(?:\.\d+)?)\s*(?:x|by)\s*\d+"#
        ])

        let weightUnit: String? = {
            if normalized.range(of: #"(?:kg|kilos|kilograms)"#, options: .regularExpression) != nil {
                return "kg"
            }
            if normalized.range(of: #"(?:lb|lbs|pounds)"#, options: .regularExpression) != nil {
                return "lb"
            }
            return weight == nil ? nil : "lb"
        }()

        let rpe = firstDouble(in: normalized, patterns: [
            #"rpe\s*(\d+(?:\.\d+)?)"#,
            #"at\s*rpe\s*(\d+(?:\.\d+)?)"#
        ])

        let repeatCount = firstInt(in: normalized, patterns: [
            #"(\d+)\s*sets"#,
            #"(\d+)\s*rounds"#
        ])
        let durationSeconds = duration(from: normalized)
        let exerciseName = inferredExerciseName(from: normalized, snapshot: sessionSnapshot)
        let set = WorkoutSetPayload(
            reps: reps,
            weight: weight,
            unit: weightUnit,
            rpe: rpe,
            durationSeconds: durationSeconds
        )

        if isUpdate {
            return .single(WorkoutActionPayload(
                action: .updateLastSet,
                set: set,
                confidence: 0.9
            ))
        }

        guard let exerciseName, !exerciseName.isEmpty else {
            return .single(WorkoutActionPayload(
                action: .clarify,
                confidence: 0.35,
                clarificationQuestion: offTaskParserReply
            ))
        }

        if !set.hasDetails {
            return .single(WorkoutActionPayload(
                action: .addExercise,
                exerciseName: exerciseName.capitalizedExerciseName,
                confidence: 0.78
            ))
        }

        return .single(WorkoutActionPayload(
            action: .addSet,
            exerciseName: exerciseName.capitalizedExerciseName,
            set: set,
            repeatCount: repeatCount,
            confidence: 0.92
        ))
    }

    private func inferredExerciseName(from text: String, snapshot: WorkoutSessionSnapshot) -> String? {
        for existingName in snapshot.exerciseNames.sorted(by: { $0.count > $1.count }) {
            if text.contains(existingName.lowercased()) {
                return existingName
            }
        }

        var candidate = text
        let removablePatterns = [
            #"update last"#,
            #"change last"#,
            #"correct last"#,
            #"i did"#,
            #"i just did"#,
            #"hit"#,
            #"log"#,
            #"add"#,
            #"a set of"#,
            #"set of"#,
            #"sets of"#,
            #"\d+\s*sets(?:\s*of)?"#,
            #"\d+\s*rounds(?:\s*of)?"#,
            #"delete"#,
            #"remove"#,
            #"for\s*\d+\s*reps"#,
            #"\d+\s*reps"#,
            #"\d+(?:\.\d+)?\s*(?:lb|lbs|pounds|kg|kilos|kilograms)"#,
            #"at\s*rpe\s*\d+(?:\.\d+)?"#,
            #"rpe\s*\d+(?:\.\d+)?"#,
            #"\d+\s*(?:seconds|second|minutes|minute|min|mins)"#,
            #"\d+(?:\.\d+)?\s*(?:x|by)\s*\d+"#,
            #"\b\d+(?:\.\d+)?\b"#,
            #"with"#,
            #"each"#,
            #"last"#,
            #"at"#,
            #"for"#,
            #"to"#,
            #"by"#
        ]

        for pattern in removablePatterns {
            candidate = candidate.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }

        candidate = candidate
            .collapsingWhitespace()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return candidate.isEmpty ? snapshot.lastExerciseName : candidate
    }

    private func setNumber(from text: String) -> Int? {
        if text.contains("last set") {
            return nil
        }

        return firstInt(in: text, patterns: [
            #"set\s*(\d+)"#,
            #"number\s*(\d+)"#
        ])
    }

    private func firstInt(in text: String, patterns: [String]) -> Int? {
        for pattern in patterns {
            if let value = firstCapture(in: text, pattern: pattern), let int = Int(value) {
                return int
            }
        }
        return nil
    }

    private func firstDouble(in text: String, patterns: [String]) -> Double? {
        for pattern in patterns {
            if let value = firstCapture(in: text, pattern: pattern), let double = Double(value) {
                return double
            }
        }
        return nil
    }

    private func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1 else {
            return nil
        }
        return Range(match.range(at: 1), in: text).map { String(text[$0]) }
    }

    private func duration(from text: String) -> Int? {
        if let minutes = firstInt(in: text, patterns: [#"(\d+)\s*(?:minutes|minute|min|mins)"#]) {
            return minutes * 60
        }
        return firstInt(in: text, patterns: [#"(\d+)\s*(?:seconds|second|sec|secs)"#])
    }
}

private extension String {
    func collapsingWhitespace() -> String {
        components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    var capitalizedExerciseName: String {
        split(separator: " ")
            .map { word in
                let lower = word.lowercased()
                return lower.prefix(1).uppercased() + String(lower.dropFirst())
            }
            .joined(separator: " ")
    }
}
