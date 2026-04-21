# Backlog And To-Dos

Last updated: 2026-04-21

This is the practical next-work list. It is split by priority so we do not overbuild before the MVP is solid.

## P0 - must stay healthy

- Keep full Xcode build passing after every code change.
- Keep manual Gym Mode input working even if microphone permission fails.
- Keep parser validation in front of workout mutations.
- Keep OpenAI keys out of source code.
- Keep SwiftData active/review restore working after relaunch.

## P1 - high-value next improvements

- Add an automated parser test target instead of relying only on debug/manual samples.
- Add more parser examples for common gym phrasing:
  - `225 x 5 on squat`
  - `same weight for 8`
  - `drop that to 135 for 12`
  - `5 sets of pullups, 8 reps each`
  - `run 20 minutes rpe 7`
- Add explicit edit controls for duration, RPE, and cardio fields in review screens.
- Add a clearer empty-state explanation in Calendar for first-time users.
- Add export/import of local workout history as JSON or CSV.
- Add a lightweight exercise alias map so `bench`, `barbell bench`, and `bench press` can merge cleanly.

## P2 - useful but not urgent

- Add a settings screen for parser mode and model name.
- Add a readiness detail screen explaining why each muscle group is red/yellow/green.
- Add search/filter for workout history.
- Add personal records view.
- Add bodyweight/cardio-specific summaries.
- Add workout templates for repeated sessions.
- Add onboarding that teaches the best voice phrases.

## P3 - later product bets

- Cloud sync.
- Account system.
- Apple Watch companion.
- HealthKit integration.
- Shareable workout summaries.
- Program planning and progression suggestions.
- Subscription/paywall decisions.

## Known gaps

- Microphone flow still needs repeated real-device testing.
- Fallback parser is intentionally simple and will miss many natural phrases.
- No formal XCTest target is currently documented in the repo.
- Exercise names are freestyle, so duplicate variants can appear.
- Readiness inference is heuristic and name-based.
- There is no backup/export path for SwiftData yet.
- No git repository is currently detected in this folder, so code history is not available through `git log` unless this project is later initialized or cloned from source control.

## Documentation upkeep tasks

- Update `PRD.md` when product scope changes.
- Update `ARCHITECTURE.md` when app structure changes.
- Update `SETUP_AND_REPRODUCTION.md` when build/run steps change.
- Update `PROJECT_HISTORY.md` after major feature milestones.
- Update this backlog when a P1/P2 item is completed or rejected.
