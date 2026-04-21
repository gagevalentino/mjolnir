# Setup And Reproduction Guide

Last updated: 2026-04-21

This guide is for rebuilding the project from a clean copy of the folder.

## What you need

- macOS.
- Full Xcode installed, not only Command Line Tools.
- iOS Simulator support installed in Xcode.
- Optional: OpenAI API key for the OpenAI parser.

Beginner note: Xcode is the Apple app used to build iPhone apps. The simulator is a fake iPhone running on the Mac.

## Folder to preserve

Keep the whole project folder together:

```text
/Users/gagebowser/Desktop/Project MJOLNIR
```

Important files/folders:

```text
ProjectMJOLNIR.xcodeproj
ProjectMJOLNIR/
ProjectMJOLNIR/Assets.xcassets/
ProjectMJOLNIR/mjolnirlogo.png
ProjectMJOLNIR/anatomy diagram 2.png
README.md
BUILD_NOTES.md
docs/
```

Do not rebuild the Xcode project from random Swift files unless the `.xcodeproj` is lost. The project file contains the build target, resource wiring, app icon setting, and source membership.

## Open in Xcode

1. Open Xcode.
2. Choose `Open Existing Project`.
3. Select `ProjectMJOLNIR.xcodeproj`.
4. Pick the `ProjectMJOLNIR` scheme near the Run button.
5. Pick an iPhone simulator.
6. Press Run.

## Terminal build command

Use this command when you want proof outside the Xcode UI:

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

Why this command: `generic/platform=iOS Simulator` avoids depending on one exact simulator name being installed.

## OpenAI parser setup

The app does not hardcode secrets. Add the key through the Xcode scheme:

1. In Xcode, click the scheme menu next to the Run button.
2. Choose `Edit Scheme`.
3. Select `Run`.
4. Open `Arguments`.
5. Under `Environment Variables`, add `OPENAI_API_KEY`.
6. Optional: add `OPENAI_WORKOUT_PARSER_MODEL` to override the default parser model.

Default parser model in code:

```text
gpt-5.4-mini
```

If `OPENAI_API_KEY` is missing, the app intentionally falls back to the local rule-based parser.

## First smoke test

This path avoids microphone issues by using manual input:

1. Run app.
2. Open `Gym Mode`.
3. Tap `Begin`.
4. In `Manual input`, type `bench press 185 for 5 reps`.
5. Tap `Enter`.
6. Confirm Bench Press appears with one set.
7. Type `squat 225 for 3 reps`.
8. Tap `End Workout`.
9. Review the workout.
10. Tap `Confirm`.
11. Open `Calendar`.
12. Tap today and confirm the workout appears.

## Microphone test

Use this only after the manual flow works:

1. Open Gym Mode.
2. Begin workout.
3. Tap the large mic button.
4. Say `deadlift 315 for 2 reps`.
5. Tap the mic again to stop.
6. Accept microphone/speech permissions if iOS asks.

If microphone fails in simulator, keep using manual input. That means the app can still be tested.

## Recreating the project manually if needed

Only use this if the `.xcodeproj` is destroyed.

1. Create a new iOS App in Xcode.
2. Product Name: `ProjectMJOLNIR`.
3. Interface: SwiftUI.
4. Language: Swift.
5. Minimum target: iOS 17 or newer.
6. Add every file under `ProjectMJOLNIR/` to the app target.
7. Add `Assets.xcassets` to Copy Bundle Resources.
8. Set App Icon source to `AppIcon`.
9. Confirm `Info.plist` is included.
10. Build once, then fix any missing target membership errors.

Beginner note: target membership means Xcode knows a file belongs to the app. If a Swift file exists on disk but is not checked into the target, Xcode acts like the file does not exist.

## Common failure fixes

### Xcode command line tools selected instead of full Xcode

Check:

```sh
xcode-select -p
```

Expected shape:

```text
/Applications/Xcode.app/Contents/Developer
```

### Simulator name not found

Use the generic destination command above, or pick an installed iPhone simulator from Xcode.

### App icon does not update in simulator

Simulator icon caching is common. Delete the app from the simulator and reinstall/run again.

### Parser does not use OpenAI

Confirm `OPENAI_API_KEY` is in the Run scheme environment. If missing, fallback parser is expected.
