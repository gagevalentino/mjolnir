# Project MJOLNIR Build Notes

Last updated: 2026-04-22

## Verified build context

Full Xcode should be selected:

```text
/Applications/Xcode.app/Contents/Developer
```

Check with:

```sh
xcode-select -p
```

Verification snapshot for 2026-04-22:

- `xcode-select -p` returned `/Applications/Xcode.app/Contents/Developer`.
- A simulator build succeeded with `generic/platform=iOS Simulator`.
- Compile-only fallback with `generic/platform=iOS` and `CODE_SIGNING_ALLOWED=NO` remains available when simulator services are unhealthy.

## First build target

Open:

```text
ProjectMJOLNIR.xcodeproj
```

Use:

```text
ProjectMJOLNIR scheme
iPhone simulator
iOS 17 or newer
```

## Preferred terminal build commands

Use this first when you want simulator behavior:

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

Why this command: it avoids depending on one exact simulator name like `iPhone 16` being installed.

If your machine reports simulator runtime/service errors, use this compile-only fallback to confirm the code still builds:

```sh
xcodebuild \
  -project ProjectMJOLNIR.xcodeproj \
  -scheme ProjectMJOLNIR \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO \
  -derivedDataPath /tmp/mjolnir-derived-ios \
  build
```

## Current parser status

- OpenAI parser exists in `ProjectMJOLNIR/Services/OpenAIWorkoutParsingService.swift`.
- Default parser model is `gpt-5.4-mini`.
- The parser checks `OPENAI_API_KEY` from environment first, then falls back to Info.plist/build-setting value.
- Shared project files should never contain a real API key. Keep `OPENAI_API_KEY` empty/disabled in shared scheme files and set it locally in your own Xcode Run scheme environment.
- If no key is configured, the app falls back to `RuleBasedWorkoutParsingService`.
- Both parser paths return the same `WorkoutActionBatch` contract and are validated before workout data changes.

## MVP smoke test

1. Launch app.
2. Open Gym Mode.
3. Tap Begin.
4. Use manual phrase: `bench press 185 pounds for 5 reps`.
5. Use manual phrase: `squat 225 for 3 reps`.
6. Use manual phrase: `update last set to 4 reps at 235 pounds`.
7. Delete a set.
8. Undo the deletion if available.
9. End workout.
10. Confirm save.
11. Open Calendar and verify today shows the completed workout.
12. Force-close and reopen app, then verify the Calendar still shows the workout.

## Known expected gaps

- Real microphone transcription still needs repeated device/simulator permission testing.
- The local fallback parser is intentionally simple and will miss complex natural phrasing.
- Device signing may need a personal Apple development team selected in Xcode.
- No formal XCTest target is currently documented in the repo.

## Last verified (2026-04-22)

Commands:

```sh
xcode-select -p
xcodebuild -project ProjectMJOLNIR.xcodeproj -scheme ProjectMJOLNIR -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath /tmp/mjolnir-derived build
xcodebuild -project ProjectMJOLNIR.xcodeproj -scheme ProjectMJOLNIR -configuration Debug -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO -derivedDataPath /tmp/mjolnir-derived-ios build
rg -n "makeDefault|configuredFromRuntime|RuleBasedWorkoutParsingService" ProjectMJOLNIR/Services/OpenAIWorkoutParsingService.swift
```
