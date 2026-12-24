# Slingshot Squad — project context

## Start here (AI agents)
Read, in order: `docs/PURPOSE.md` → `docs/FEATURES.md` → `docs/devlog/INDEX.md` → newest file in `docs/devlog/days/`.
**At the end of every work session** (mandatory): append to today's `docs/devlog/days/YYYY-MM-DD.md` (good and bad, verified vs not), add/update the row in `docs/devlog/INDEX.md`, and update `docs/FEATURES.md`. Rules: `docs/devlog/README.md`.

iOS 18+ and macOS 15+ (one multiplatform target) SwiftUI + RealityKit game. An original slingshot physics game: aim with DualSense gyro, R2 for power, release to fire at a destructible 3D tower. Birds wear friends' faces (photo → Vision face crop → texture). Not a recreation of any existing game: own name, characters, art and levels.

## Constraints
- Apple only (iOS, Swift). Everything free: Xcode, free Apple ID sideloading (7-day expiry), no TestFlight/App Store, no paid APIs.
- Input: GameController (`GCController`, `GCDualSenseGamepad`: motion, adaptive triggers, haptics). The Simulator has no controller motion; unit-test pure logic with `xcodebuild test`.
- Landscape only on iPhone; resizable window (min 900×520) on Mac.
- Shared code by default; use `#if os(macOS)` / `#if os(iOS)` only for real platform differences. No Mac Catalyst.
- User is an AI engineer, new to RealityKit/GameController/SwiftUI. Keep explanations short.

## Roadmap
1. Controller readout: live pitch, roll, trigger values on screen.
2. 3D scene: slingshot, projectile, physics, destructible block tower.
3. Gyro aim, R2 power, release-to-fire, recenter button, haptics.
4. Friends' faces: import photo, Vision face crop, texture onto bird.
5. Levels (JSON), scoring, polish.
6. Multiplayer: local co-op first, GameKit later.

## Conventions
- Keep RealityKit/GameController/Vision code thin (`Game/`, `Input/`, `Characters/`); put aim math, power curves, scoring and level rules in plain Swift types (`Core/`) with unit tests.
- SwiftUI + Observation (`@Observable`).
- Small commits to `main` (solo project).

## Layout
`SlingshotSquad/{App,UI,Core,Input}` now; add `Game`, `Characters`, `Multiplayer`, `Resources/Levels` as milestones need them. `SlingshotSquadTests`, `Config/Info.plist`, `docs/` (`PURPOSE.md`, `FEATURES.md`, `devlog/`). Folders are synchronized groups: new files appear in Xcode without editing the project file.

## Build
```
xcodebuild -project SlingshotSquad.xcodeproj -scheme SlingshotSquad -destination 'generic/platform=iOS' build
xcodebuild -project SlingshotSquad.xcodeproj -scheme SlingshotSquad -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
xcodebuild -project SlingshotSquad.xcodeproj -scheme SlingshotSquad -destination 'platform=macOS' -allowProvisioningUpdates -derivedDataPath build test
```
Mac app after a build: `open build/Build/Products/Debug/SlingshotSquad.app`.
Device runs (team set to the personal team `2M3R52NDU3`):
```
xcodebuild -project SlingshotSquad.xcodeproj -scheme SlingshotSquad -destination 'generic/platform=iOS' -allowProvisioningUpdates -derivedDataPath build build
xcrun devicectl device install app --device <udid> build/Build/Products/Debug-iphoneos/SlingshotSquad.app
xcrun devicectl device process launch --terminate-existing --device <udid> com.askakhil.slingshotsquad
```
Launch fails while the phone is locked; unlock it first.
