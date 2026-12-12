# Development log — how this works

This folder is the full, honest history of the app: what was built, what broke, what was tried and dropped, and why. It exists so any AI agent (or human) can pick the project up cold.

## Read order for an agent
1. `../PURPOSE.md` — what the app is for and who it is for.
2. `../FEATURES.md` — every feature, its status, and details.
3. `INDEX.md` — one line per day, newest last.
4. The latest file in `days/` — where work stopped.

## Rules (mandatory, every work session)
- Create or append `days/YYYY-MM-DD.md` for the day you worked. Never rewrite past days; add a correction note instead.
- Log **everything**: good and bad. Failed builds, wrong guesses, reverted ideas, dead ends, measurements, device-vs-simulator caveats.
- Add one row to `INDEX.md` for the day (and update it if the day grows).
- Update `../FEATURES.md` whenever a feature is added, changed, broken, fixed or removed (status + details + date).
- State what was **verified** (build, tests, device run) and what was **not**.
- Record deviations from what the user asked, and open questions.

## Day file template
```
# YYYY-MM-DD
**Goal of the day:** …
## Timeline
- [HH:MM or order] what happened
## Changes (good)
## Problems / mistakes / reverts (bad)
## Decisions & why
## Measurements / results
## Verified vs not verified
## Open questions / next
## Commits
```

