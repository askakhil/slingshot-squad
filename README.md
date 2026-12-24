# Slingshot Squad

Two original games in one app for iPhone and Mac. Every shape, picture and sound is made by code.

**Wick and the Lighthouse.** A 3D platformer. You are a small walking lantern who climbs lighthouses and relights their lamps. Four levels: a clear day, a sunset, ice, and a storm with something guarding the last lamp. On an iPhone it can stand on your own floor or table.

![Wick climbing the lighthouse](docs/images/wick.jpg)

**Slingshot Siege.** Pull, let go, and bring the tower down. Six towers, with bombs, shots that split in three, sliding steel and chain reactions.

![Slingshot Siege](docs/images/siege.jpg)

## Status (2026-12-24)

| What | State |
|---|---|
| Both games on the Mac | Playable, 47 tests pass. Scripted players finish every level |
| Both games on iPhone | Build. Tried with touch in the simulator |
| TV from the phone (AirPlay or cable) | Works with a simulated TV, not yet tried on a real one |
| Wick in AR, vibration, controller, glasses | Built, not yet tried on real hardware |

Full list: `docs/FEATURES.md`. Day-by-day history (good and bad): `docs/devlog/INDEX.md`.

## Run

Open `SlingshotSquad.xcodeproj`, pick "My Mac" or your iPhone, set Team to your Apple ID, Run. Needs iOS 18 or macOS 15.

| | Wick | Siege |
|---|---|---|
| Mac | Arrow keys or WASD, space to jump, drag to look | Point, drag back, let go |
| iPhone | Left thumb to run, right thumb to jump | Touch to aim, drag back, let go |
| Controller | Left stick, A or Cross | Right stick, R2 |

## Next

Try AR, vibration and the glasses on a real phone, then gyro aim, friends' faces on the projectiles, and playing together.
