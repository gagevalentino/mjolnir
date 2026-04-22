# QA Checklist

Last updated: 2026-04-21

Use this before saying the app is ready after a change.

## Build check

Run:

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

Pass means Xcode produced the app without compile/project errors.

## Gym Mode manual smoke test

1. Launch app.
2. Open Gym Mode.
3. Tap `Begin`.
4. Type `bench press 185 for 5 reps`.
5. Tap `Enter`.
6. Confirm Bench Press appears with one set.
7. Type `squat 225 for 3 reps`.
8. Confirm Squat appears with one set.
9. Confirm Squat appears above Bench Press in the Live Workout panel.
10. Confirm the Workout Progress row for Bench Press shows a Chest muscle tag.
11. Confirm the Workout Progress row for Squat shows a Quads muscle tag.
12. Delete one set.
13. Tap Undo if enabled.
14. Confirm the set returns.
15. Tap `End Workout`.
16. Review workout.
17. Change workout title.
18. Tap `Confirm`.

## Calendar smoke test

1. Open Calendar.
2. Tap today's date.
3. Confirm exercise count badge is greater than `0`.
4. Tap the saved workout.
5. Confirm detail screen opens.
6. Tap Edit.
7. Change an exercise or set value.
8. Save changes.
9. Leave and reopen detail.
10. Confirm the edit persisted.
11. Delete workout.
12. Confirm Calendar no longer shows it for that day.

## Relaunch persistence smoke test

1. Start a workout.
2. Add one manual set.
3. Close app or background it.
4. Reopen app.
5. Open Gym Mode.
6. Confirm the active workout was recovered.
7. End workout into review.
8. Close/reopen again.
9. Confirm review state was recovered.

## Parser safety smoke test

Use manual input:

- `bench press 185 for 5 reps` should add a set.
- `update last set to 4 reps at 195 pounds` should update the last set.
- `finish workout` should move the workout into review.
- `add it` should clarify or reject instead of guessing. If the parser sees no usable exercise/workout data, it should say exactly `get back to work, chief`.
- `run 20 minutes rpe 7` should log cardio/duration if parser supports it.

## Asset smoke test

1. Confirm Home shows the anatomy readiness image.
2. Confirm readiness dots appear on the image.
3. Confirm app icon exists in simulator/home screen after reinstall.

## Beginner definition of done

A change is not done just because the code compiles. It is done when:

- The app builds.
- The main user path still works.
- Bad parser input fails safely.
- Saved workouts survive navigation or relaunch.
- Docs are updated if behavior changed.
