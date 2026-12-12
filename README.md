# Slingshot Squad

Aim with a PS5 controller's gyro, pull R2 for power, release to fling a bird with your friend's face on it at a 3D block tower. An original slingshot physics game.

iOS 17+, Swift/SwiftUI + SceneKit, Apple-only, free to build (free Apple ID sideloading). Needs a DualSense (or any extended gamepad) paired to the iPhone.

## Status (2026-12-12)

Milestone 1 (controller readout) built and installed on an iPhone; not yet tried with a controller.

| Feature | State |
|---|---|
| Project scaffold, launch-power mapping | Builds, unit-tested |
| Controller readout: pitch, roll, L2/R2, sticks, buttons | Installed on device, untested with a controller |

Full list: `docs/FEATURES.md`. Day-by-day history (good and bad): `docs/devlog/INDEX.md`.

## Run

1. Pair a DualSense with the iPhone (Settings → Bluetooth, hold PS + Create until the light flashes).
2. Open `SlingshotSquad.xcodeproj`, pick your iPhone, set Team to your Apple ID, Run.

## Roadmap

1. Controller readout: live pitch, roll and trigger values on screen.
2. 3D scene: slingshot, projectile, physics, destructible block tower.
3. Gyro aim, R2 power, release-to-fire, recenter button, haptics.
4. Friends' faces: import a photo, crop the face with Vision, texture it onto the bird.
5. Levels, scoring, polish.
6. Multiplayer: local co-op first, GameKit later.
