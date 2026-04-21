# Decisions Log

Last updated: 2026-04-21

This file records important decisions so future work does not reopen the same questions without a reason.

## 1. Local-first MVP

Decision: use SwiftData local persistence first.

Why:

- Fast to build.
- No account system needed.
- Good enough for MVP workout history.
- Easier to debug than cloud sync.

Tradeoff: no cross-device sync yet.

## 2. Manual input remains part of Gym Mode

Decision: keep manual typed input even though voice is the headline feature.

Why:

- Simulator microphone permissions can block testing.
- Users need a fallback when speech capture fails.
- It makes parser testing much faster.

Tradeoff: slightly more UI, but worth it.

## 3. Parser output must be strict action JSON

Decision: parser returns `WorkoutActionBatch`, not prose.

Why:

- The app can validate structured data.
- Bugs are easier to inspect.
- OpenAI and local fallback can share one contract.

Tradeoff: parser prompts/schema are more rigid.

## 4. Validate before mutating workouts

Decision: `WorkoutActionValidator` sits between parser and SwiftData mutations.

Why:

- Prevents bad parser output from corrupting saved workouts.
- Keeps safety rules centralized.
- Makes future automated tests easier.

Tradeoff: every new parser action needs validator support.

## 5. Clarify instead of guessing

Decision: ambiguous commands should produce a clarification question or rejection.

Why:

- Wrong workout data is worse than asking one extra question.
- Voice commands are noisy.
- User trust matters more than looking clever.

Tradeoff: some commands will feel slower until parser coverage improves.

## 6. Review before saving

Decision: ending a workout moves into review mode, not directly completed history.

Why:

- Parser/speech mistakes are expected.
- User can fix the workout while context is fresh.
- Completed history should be cleaner than raw live logs.

Tradeoff: one extra confirmation step.

## 7. Calendar is a main workflow, not a passive log

Decision: Calendar supports detail, edit, delete, weekly summary, and readable badges.

Why:

- Workout history is only useful if the user can inspect and fix it.
- Completed-workout edits should not require returning to Gym Mode.

Tradeoff: Calendar has more code and more QA paths.

## 8. Use Xcode build verification

Decision: validate with `xcodebuild`, not raw Swift compiler checks.

Why:

- SwiftUI/SwiftData project behavior depends on Xcode target settings.
- Asset catalogs and app icons require project wiring.
- Raw compiler checks can miss real app build failures.

Tradeoff: builds are slower, but more trustworthy.
