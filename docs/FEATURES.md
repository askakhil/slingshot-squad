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
| 4 | 3D scene, physics, destructible tower | 🔵 | | Milestone 2 |
| 5 | Gyro aim, R2 power, release-to-fire, recenter, haptics | 🔵 | | Milestone 3 |
| 6 | Friends' faces on birds (Vision crop) | 🔵 | | Milestone 4 |
| 7 | Levels, scoring, polish | 🔵 | | Milestone 5 |
| 8 | Multiplayer (local co-op, then GameKit) | 🔵 | | Milestone 6 |
