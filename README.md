# Slingshot Squad

Two original games in one app for iPhone and Mac. Every shape, picture and sound is made by code.

**Wick and the Lighthouse.** A 3D platformer. You are a small walking lantern who climbs a lighthouse and relights its lamp. On an iPhone it can stand on your own floor or table.

![Wick climbing the lighthouse](docs/images/wick.jpg)

**Slingshot Siege.** Pull, let go, and bring a tower down in five shots.

![Slingshot Siege](docs/images/siege.jpg)

## Status (2026-12-24)

| What | State |
|---|---|
| Both games on the Mac | Playable, 60 fps on an M1 Pro, 36 tests pass |
| Both games on iPhone | Build. Wick tried with touch in the simulator |
| Wick in AR, vibration, controller, glasses or TV from the phone | Built, not yet tried on real hardware |

Full list: `docs/FEATURES.md`. Day-by-day history (good and bad): `docs/devlog/INDEX.md`.

## Run

Open `SlingshotSquad.xcodeproj`, pick "My Mac" or your iPhone, set Team to your Apple ID, Run. Needs iOS 18 or macOS 15.

| | Wick | Siege |
|---|---|---|
| Mac | Arrow keys or WASD, space to jump, drag to look | Point, drag back, let go |
| iPhone | Left thumb to run, right thumb to jump | Touch to aim, drag back, let go |
| Controller | Left stick, A or Cross | Right stick, R2 |

## Next

Try AR, vibration and the glasses on a real phone, then gyro aim, friends' faces on the projectiles, more levels, and playing together.
