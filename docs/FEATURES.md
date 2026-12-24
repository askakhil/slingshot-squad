# Features — Slingshot Squad

Status: ✅ shipped (built + tested) · 🟡 built, not run on a device · 🔵 planned · ❌ broken · 🗑 removed.
Keep this file current; log the story of each change in `devlog/days/`.

| # | Feature | Status | Since | Notes |
|---|---------|--------|-------|-------|
| 1 | Project scaffold (SwiftUI app, landscape, controller Info.plist keys) | ✅ builds | 2026-12-12 | Not run on a device |
| 2 | Launch power: R2 0–1 → launch speed (clamped, linear) | ✅ unit-tested | 2026-12-12 | Range 4–24 is a placeholder |
| 3 | Controller readout: pitch/roll, L2/R2, sticks, pressed buttons, raw accel/gyro, Hz, battery | 🟡 installed on iPhone 16 Pro Max, not yet seen running | 2026-12-12 | Tilt from attitude → gravity → raw accel, whichever the controller has; sign/axis convention unverified on a DualSense |
| 10 | Mac version: same target, macOS 14+ (`SUPPORTED_PLATFORMS` iphoneos + macosx, no Catalyst) | ✅ builds, unit tests pass on Mac | 2026-12-12 | Not opened yet; DualSense on Mac not tried |
| 9 | Tilt math (gravity or quaternion → pitch/roll) | ✅ unit-tested (8 tests) | 2026-12-12 | `Core/Tilt` |
| 4 | 3D rooftop arena, physics, 12-piece tower with an exploding drum (RealityKit) | ✅ on Mac | 2026-12-24 | `Game/`; 60 fps in the window; two eyes 77 fps, plus TV view 49 fps, measured before the slingshot was added (M1 Pro) |
| 5 | Controller for the slingshot: right stick aims, R2 pulls with resistance, letting go fires. Gyro aim still planned | 🟡 built, not tried with a controller | 2026-12-24 | `Game/Siege` |
| 6 | Friends' faces on birds (Vision crop) | 🔵 | | Milestone 4 |
| 7 | Scoring: stars by shots used, play again | ✅ unit-tested | 2026-12-24 | `Core/Slingshot`; 85% of the pieces must fall |
| 8 | Multiplayer (local co-op, then GameKit) | 🔵 | | Milestone 6 |
| 11 | XR on the VITURE glasses: one view per eye, head tracking | 🔵 | | Needs a 3D mode the glasses accept |
| 12 | TV view with its own camera; friends join from their phones | 🔵 | | TCL Q7 |
| 13 | Slingshot Siege with mouse or touch: point, drag back, let go | 🟡 Mac: tested with scripted mouse events; iPhone: builds, not run | 2026-12-24 | `Game/Siege`, `UI/SiegeView` |
| 14 | Wick and the Lighthouse: 3D platformer, four lighthouses and a final boss | ✅ Mac (tests climb all four); 🟡 iPhone simulator | 2026-12-24 | `Core/Climb`, `Game/Lighthouse`, `Game/WickGame` |
| 15 | Wick in AR: stands on a floor or table, three sizes | 🟡 builds, never run on a phone | 2026-12-24 | `UI/RoomView` |
| 16 | Haptics with a strength slider, on the phone or a controller | 🟡 recipes unit-tested, never felt | 2026-12-24 | `Core/Feel`, `Input/Haptics` |
| 17 | Big screen without a Mac: AirPlay, cable or glasses show the game and score, phone is the controller | 🟡 works with a simulated TV on iOS 27; not tried on a real one | 2026-12-24 | `UI/BigScreen`; flat picture, no head tracking. AR is mirrored instead |
| 18 | Slingshot Siege campaign: six towers, bombs, triples, steel, a sliding gate, chain reactions | ✅ Mac (tests win all six) | 2026-12-24 | `Core/Towers`, `Game/Bricks` |
| 19 | Progression: finishing opens the next level, best results saved | ✅ unit-tested, tried in the simulator | 2026-12-24 | `Core/Progress` |
| 20 | Level pickers, next button, endings with fireworks | 🟡 simulator; endings only drawn off screen | 2026-12-24 | `UI/LevelsView` |
