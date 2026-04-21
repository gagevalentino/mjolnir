# Project MJOLNIR

Project MJOLNIR is an iPhone-only SwiftUI workout tracker MVP.

## What works now

- Three tabs: Home, Calendar, and Gym Mode.
- Local workout history using SwiftData, Apple's local iOS persistence layer.
- Gym Mode can start a workout, accept tap-to-talk speech or manual typed input, parse workout phrases, render exercises and sets live, end the workout, and show an editable review screen before saving.
- Gym Mode uses an OpenAI parser when an API key is configured. If no key is present, it falls back to the local rule-based parser so the app still works offline.
- The Home tab shows a readiness anatomy diagram for traps, delts, biceps, triceps, forearms, chest, abs, quads, hamstrings, glutes, calves, and heart.
- The Calendar tab has month/week views, weekly summary, selected-day workout cards, completed-workout detail, editing, and deletion.

## Docs for rebuilding from scratch

Start here if you need to reproduce or explain the project:

- `AGENTS.md` - working rules for future coding agents, including the reusable documentation structure for new projects.
- `docs/PRD.md` - product requirements and MVP contract.
- `docs/SETUP_AND_REPRODUCTION.md` - clean setup, build, OpenAI config, and smoke tests.
- `docs/ARCHITECTURE.md` - beginner map of how the app works internally.
- `docs/PROJECT_HISTORY.md` - how the project was built up to this point.
- `docs/BACKLOG.md` - to-dos, known gaps, and future features.
- `docs/QA_CHECKLIST.md` - repeatable manual test paths.
- `docs/DECISIONS.md` - engineering/product decisions and tradeoffs.

## Beginner map

- `ProjectMJOLNIRApp.swift` starts the app and creates the local database.
- `Models/WorkoutModels.swift` defines the saved data: workout sessions, exercises, sets, and transcript events.
- `ViewModels/WorkoutSessionManager.swift` is the main gym workflow brain. It starts workouts, receives transcripts, asks the parser for an action, validates that action, then changes the local workout.
- `Services/OpenAIWorkoutParsingService.swift` is the OpenAI parser. It asks OpenAI for strict JSON only, then the app validates the result before changing the workout.
- `Services/RuleBasedWorkoutParsingService.swift` is the no-network fallback parser. It keeps Gym Mode usable when there is no API key.
- `Services/SpeechTranscriptionService.swift` is the Apple Speech wrapper. Replace or improve this if you want a different transcription provider.
- `Views/Home`, `Views/Calendar`, and `Views/GymMode` hold the three visible app areas.

## Parser action shape

The app expects the parser to return one strict JSON object with an `actions` array. Set details live inside `set`, while top-level fields describe the action itself.

```json
{
  "actions": [
    {
      "action": "add_set",
      "exercise_name": "bench press",
      "new_exercise_name": null,
      "set_number": null,
      "set": {
        "reps": 5,
        "weight": 185,
        "unit": "lb",
        "rpe": null,
        "duration_seconds": null
      },
      "repeat_count": null,
      "confidence": 0.92,
      "clarification_question": null
    }
  ]
}
```

## How to run

1. Open `ProjectMJOLNIR.xcodeproj` in Xcode.
2. Pick an iPhone simulator or a real iPhone.
3. Press Run.
4. In Gym Mode, tap Begin.
5. Use manual input first so you can verify the parser without fighting simulator microphone permissions.

## OpenAI parser setup

Current project state (verified 2026-04-21):

- `OPENAI_API_KEY` is currently present in Xcode build settings for this workspace.
- Runtime config checks environment variables first, then falls back to Info.plist values (`OPENAI_API_KEY` / `OpenAIAPIKey`).
- Beginner-safe default still works: if no usable key is found, the app uses the local rule-based parser.

Recommended setup (safer for local dev and sharing):

1. In Xcode, open the scheme menu near the Run button.
2. Choose Edit Scheme.
3. Pick Run, then Arguments.
4. Under Environment Variables, add `OPENAI_API_KEY` with your OpenAI API key.
5. Optional: add `OPENAI_WORKOUT_PARSER_MODEL` if you want to override the default `gpt-5.4-mini` parser model.
6. If this project will be shared, remove any real key from build settings first.

Beginner note: if no valid `OPENAI_API_KEY` is found from either source, Gym Mode uses the local fallback parser. That is intentional so you can still test the app without network/API setup.

## Known MVP limits

- The no-network fallback parser is intentionally simple. It handles phrases like `bench press 185 pounds for 5 reps`, `update last set to 4 reps`, and `finish workout`.
- Exercise names are freestyle, so unknown names are still saved. Readiness only updates when the app can infer a muscle group from the exercise name.
- There is no cloud sync, account system, fixed exercise database, or analytics layer yet.

## Last verified (2026-04-21)

Commands used:

```sh
xcode-select -p
xcodebuild -project ProjectMJOLNIR.xcodeproj -scheme ProjectMJOLNIR -configuration Debug -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -derivedDataPath /tmp/mjolnir-derived-ios build
```

Parser wiring verified in code:

```sh
rg -n "makeDefault|configuredFromRuntime|RuleBasedWorkoutParsingService" ProjectMJOLNIR/Services/OpenAIWorkoutParsingService.swift
```
