# Architecture Notes

Last updated: 2026-04-21

## Big picture

Project MJOLNIR is a local-first SwiftUI app. Data is saved on-device using SwiftData. The UI is split into three tabs: Home, Calendar, and Gym Mode.

Simple mental model:

```text
User speaks/types gym phrase
        v
WorkoutSessionManager receives text
        v
Parser returns safe structured action JSON
        v
WorkoutActionValidator checks it
        v
WorkoutSessionManager mutates SwiftData models
        v
SwiftUI screens update from saved local data
```

## App entry

- `ProjectMJOLNIR/ProjectMJOLNIRApp.swift`
  - Starts the app.
  - Creates the SwiftData `ModelContainer`.
  - Registers saved model types.

- `ProjectMJOLNIR/ContentView.swift`
  - Owns the three-tab shell.
  - Routes between Home, Calendar, and Gym Mode.

## Data model

- `ProjectMJOLNIR/Models/WorkoutModels.swift`

Saved objects:

- `WorkoutSession`: one workout.
- `WorkoutExercise`: one exercise inside a workout.
- `WorkoutSet`: one logged set inside an exercise.
- `TranscriptEvent`: one captured voice/manual phrase plus parser result/error.

Important status values:

- `active`: workout is in progress.
- `reviewing`: workout ended but user is reviewing before save.
- `completed`: workout is saved into history.

## Gym workflow brain

- `ProjectMJOLNIR/ViewModels/WorkoutSessionManager.swift`

This is the highest-risk file because it changes workout data.

Responsibilities:

- Start workout.
- Restore active/review workout after app relaunch.
- Handle mic and manual transcripts.
- Call parser.
- Validate parser result.
- Apply add/update/delete/finish actions.
- Save SwiftData changes.
- Maintain undo stack.
- Prevent duplicate active sessions by restoring existing saved active/review sessions first.

## Parser layer

- `ProjectMJOLNIR/Services/WorkoutActionPayload.swift`
  - Defines the action JSON shape used by both OpenAI and fallback parsing.

- `ProjectMJOLNIR/Services/WorkoutActionValidator.swift`
  - Blocks unsafe or malformed parser actions before data mutation.

- `ProjectMJOLNIR/Services/OpenAIWorkoutParsingService.swift`
  - Calls OpenAI Responses API.
  - Requests strict JSON schema output.
  - Uses `gpt-5.4-mini` by default.
  - Returns `clarify` for unclear commands instead of guessing.

- `ProjectMJOLNIR/Services/RuleBasedWorkoutParsingService.swift`
  - Local no-network fallback.
  - Good for simulator and basic tests.
  - Intentionally simple and easier to delete later if the OpenAI parser fully replaces it.

- `ProjectMJOLNIR/Services/ParserDebugSamples.swift`
  - DEBUG-only sample/parser check support.

## Speech layer

- `ProjectMJOLNIR/Services/SpeechTranscriptionService.swift`

Wraps Apple Speech APIs for tap-to-talk capture.

Important fallback: Gym Mode also has manual input so testing is not blocked by simulator mic permissions.

## Screens

### Home

- `ProjectMJOLNIR/Views/Home/HomeView.swift`
- `ProjectMJOLNIR/Views/Home/ReadinessCalculator.swift`

Home reads completed sessions and turns them into readiness signals. Unknown exercise names are still saved, but they do not affect muscle readiness unless the app can infer muscle groups from the name.

### Gym Mode

- `ProjectMJOLNIR/Views/GymMode/GymModeView.swift`
- `ProjectMJOLNIR/Views/GymMode/WorkoutOverviewView.swift`

Gym Mode owns the live workout UI and review/edit UI. `WorkoutOverviewView` is reused by Calendar when editing completed workouts.

### Calendar

- `ProjectMJOLNIR/Views/Calendar/CalendarView.swift`
- `ProjectMJOLNIR/Views/Calendar/WorkoutDetailView.swift`

Calendar is the main history surface. It supports month/week display, weekly summary, selected-day details, completed-workout editing, and deletion.

## Theme and assets

- `ProjectMJOLNIR/Theme/AppTheme.swift`
  - Shared colors, panels, and button style.

- `ProjectMJOLNIR/Assets.xcassets/`
  - App icon.
  - Accent color.
  - Anatomy readiness image.

- `ProjectMJOLNIR/mjolnirlogo.png`
  - Source image used to generate the app icon assets.

- `ProjectMJOLNIR/anatomy diagram 2.png`
  - Source image for the Home readiness art.

## Safety principles

- Parser output is never trusted directly.
- Validation happens before mutation.
- Ambiguous workout phrases should clarify instead of guessing.
- No OpenAI API keys are hardcoded.
- Manual input remains available as a fallback test path.
- SwiftData is the source of truth for saved workout state.
