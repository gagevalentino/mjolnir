# Project History

Last updated: 2026-04-21

This is a plain-English record of how the current project was built up. It is not a git log. It exists so a new person can understand why the app looks the way it does.

## 1. Initial MVP direction

The project started as an iPhone-only SwiftUI workout tracker called Project MJOLNIR.

Early product shape:

- Home for readiness.
- Calendar for workout history.
- Gym Mode for live workout logging.
- Local-first storage with SwiftData.

The core constraint was speed: logging during a workout must be faster than traditional form-heavy trackers.

## 2. Local workout model

The saved data model was built around four objects:

- Workout session.
- Exercise.
- Set.
- Transcript event.

This made it possible to save both the structured workout and the original text that created it.

Why that matters: if the parser makes a mistake, the original transcript can explain what happened.

## 3. Gym Mode live logging

Gym Mode became the main workflow:

1. Start workout.
2. Capture spoken or typed phrase.
3. Parse phrase into an action.
4. Validate action.
5. Update the active workout.
6. End into review mode.
7. Confirm into completed history.

Manual input was kept because simulator microphones and speech permissions can block testing.

## 4. Parser contract hardening

The parser was shaped around a strict action payload instead of loose text.

The important contract became:

- Parser returns structured JSON.
- Set details live under nested `set`.
- Top-level fields describe the action.
- Validator checks every action before mutation.
- Ambiguous phrases should return `clarify`.

This is the difference between a fun demo and something safe enough to use during a real workout.

## 5. OpenAI parser plus fallback

The app now attempts to use `OpenAIWorkoutParsingService` when `OPENAI_API_KEY` is available.

If no key is configured, it uses `RuleBasedWorkoutParsingService`.

Why this was done:

- OpenAI handles natural phrasing better.
- Rule-based fallback keeps the app usable offline and testable without secrets.
- Both parsers share the same protocol and output contract, so the rest of the app does not care which parser produced the action.

Later parser behavior update: when the parser sees no usable exercise/workout data, it returns the fixed clarification text `get back to work, chief`. Normal missing-detail workout clarifications can still ask a direct question.

## 6. Active workout editing and undo

Gym Mode gained practical recovery controls:

- Delete exercise during an active workout.
- Delete set during an active workout.
- Undo last parser/delete action where supported.
- Clear status message.
- Finger-friendly visible controls.

Why this matters: voice parsing will sometimes be wrong. The user needs fast correction tools without leaving the workout.

## 7. Persistence and duplicate-session guard

The app was updated to restore active or review workouts from SwiftData after relaunch/foreground.

Important behavior:

- Review state wins over active state when restoring.
- Starting a workout first checks for an existing unfinished workout.
- This prevents multiple simultaneous active sessions.

## 8. Calendar became a real history surface

Calendar moved beyond simple dots/history.

Added behavior:

- Month view.
- Week view.
- Weekly summary.
- Day workout cards.
- Completed workout detail.
- Edit completed workout.
- Delete completed workout.
- Exercise-count badges.
- Red `0` bubbles for zero-training days.

## 9. Gym Mode live ordering and muscle tags

Gym Mode now keeps the most recently logged exercise at the top of the active Live Workout panel.

Workout Progress rows also show a compact muscle-group tag for each logged set, using the app's existing name-based readiness inference.

Why this matters: during a live workout, the user needs the latest thing they touched near their thumb, and they need to see whether the app tagged the exercise to the expected target muscle.

The intended flow is:

```text
Save workout -> Calendar -> tap day -> tap workout -> detail opens -> edit or delete
```

## 9. Home readiness and assets

Home uses a local stripped-down anatomy readiness image and marker coordinates. App icon assets were generated from `mjolnirlogo.png` and wired through the asset catalog.

Important asset names:

- `AnatomyReadiness`
- `AppIcon`

The Home readiness diagram was later replaced with `ProjectMJOLNIR/newdiagram.png` to remove incorrect baked-in labels and arrows. The app still bundles it through the existing `AnatomyReadiness` asset name, so the SwiftUI image lookup did not need to change.

## 10. Build verification pattern

The reliable build path became Xcode/xcodebuild, not raw `swiftc`.

Reason: SwiftUI and SwiftData rely on Xcode project settings, generated code, and app target membership. A raw Swift compiler check can pass/fail for the wrong reasons.

Preferred build command:

```sh
xcodebuild \
  -project ProjectMJOLNIR.xcodeproj \
  -scheme ProjectMJOLNIR \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/mjolnir-derived \
  build
```
