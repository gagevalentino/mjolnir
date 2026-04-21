# Project MJOLNIR PRD

Last updated: 2026-04-21

## Product summary

Project MJOLNIR is an iPhone-only SwiftUI workout tracker MVP for fast gym logging. The main bet is simple: logging a workout should feel faster than typing into a spreadsheet or traditional tracker.

The app has three main surfaces:

- Home: readiness view showing muscle/cardio recovery.
- Calendar: workout history, weekly summary, and completed-workout detail/edit/delete.
- Gym Mode: live workout logging through tap-to-talk or manual typed input.

## Target user

A lifter who wants to log workouts during training without fighting forms, tiny buttons, or complex setup.

## Core problem

Most workout apps slow the user down during the workout. The MVP should let the user say or type natural phrases like `bench press 185 for 5 reps`, then turn that into structured workout history.

## MVP goals

- Start a workout quickly.
- Log exercises and sets from natural gym phrases.
- Let the user review and correct logged data before saving.
- Persist workout history locally on the device.
- Show useful history in Calendar.
- Show readiness/recovery signals on Home.
- Keep working without OpenAI configured by using a local fallback parser.

## Non-goals for the current MVP

- No account system.
- No cloud sync.
- No social features.
- No fixed exercise database.
- No paid subscription/paywall.
- No full analytics dashboard.
- No Apple Watch companion yet.

## Current features

### Home

- Dark MJOLNIR visual style.
- Readiness anatomy image from the local asset catalog.
- Readiness markers for traps, delts, biceps, triceps, forearms, chest, abs, quads, hamstrings, glutes, calves, and heart.
- Cardiovascular readiness bar.
- Readiness uses completed workout history stored in SwiftData.

### Gym Mode

- Begin active workout.
- Tap-to-talk speech capture through Apple Speech APIs.
- Manual input field for simulator-safe testing.
- OpenAI parser when `OPENAI_API_KEY` is configured.
- Rule-based fallback parser when no key is configured.
- Live exercise/set rendering.
- Delete exercise during active workout.
- Delete set during active workout.
- Undo last parser/delete action where supported.
- Clear status message.
- End workout into review mode.
- Resume workout from review.
- Confirm workout into completed history.
- Recover active/review workout after app relaunch.
- Defensive guard against multiple simultaneous active sessions.

### Calendar

- Month view.
- Week view.
- Visible exercise-count badge on each day.
- Red `0` badge for zero-training days.
- Weekly summary: workouts, exercises, sets, minutes.
- Selected-day workout cards.
- Completed workout detail screen.
- Edit completed workout.
- Delete completed workout.

## Parser contract

The parser must output a `WorkoutActionBatch`, which contains one or more `WorkoutActionPayload` items.

Supported actions:

- `add_exercise`
- `add_set`
- `update_exercise`
- `update_set`
- `update_last_set`
- `delete_exercise`
- `delete_set`
- `finish_workout`
- `clarify`

Canonical shape:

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

Safety rule: unclear commands should return `clarify`, not guessed workout data.

## Acceptance smoke test

Use this path before calling the MVP healthy:

1. Open app.
2. Go to Gym Mode.
3. Tap `Begin`.
4. Type `bench press 185 for 5 reps` into Manual input.
5. Confirm one bench press set appears.
6. Type `squat 225 for 3 reps`.
7. Confirm one squat set appears.
8. Delete one set.
9. Use undo if available and confirm the set returns.
10. End workout.
11. Review workout.
12. Confirm workout.
13. Go to Calendar.
14. Tap today.
15. Open the saved workout detail.
16. Edit something small, save, and confirm it persists.
17. Delete workout and confirm Calendar updates.

## Success metrics for this stage

- The app builds in Xcode with no project-file errors.
- A non-technical user can create and save a workout without knowing the code.
- Manual input flow works even if microphone permissions are blocked.
- Calendar proves saved data survived app navigation/relaunch.
- Parser failures are safe and visible instead of silently corrupting workout data.
