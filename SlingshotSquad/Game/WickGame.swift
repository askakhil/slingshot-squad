import GameController
import Metal
import Observation
import RealityKit
import simd

/// Wick and the Lighthouse: joins the rules, the picture, the sounds and whatever you are holding.
@MainActor @Observable
final class WickGame {
    struct Hud: Equatable { var sparks = 0, hearts = 3, embers = 0, won = false, seconds = 0, note: String? }
    private(set) var hud = Hud()
    let level = Level.lighthouse
    @ObservationIgnored let world: Lighthouse
    @ObservationIgnored let sounds = Sounds()
    @ObservationIgnored private(set) var climb: Climb
    /// What the player is doing: `stick` is x right and y away from you.
    @ObservationIgnored var stick = SIMD2<Float>.zero
    @ObservationIgnored var jump = false
    @ObservationIgnored var keys: Set<Character> = []
    @ObservationIgnored var turnView: Float = 0
    @ObservationIgnored var autopilot: ((Climb) -> Climb.Input)?              // tests and pictures
    @ObservationIgnored private var stage: Stage?
    @ObservationIgnored private var clock: Float = 0
    @ObservationIgnored private var noteUntil: Float = 0
    @ObservationIgnored private var angle: Float = 0
    @ObservationIgnored private var eye = SIMD3<Float>(0, 4, 17)
    @ObservationIgnored private var aim = SIMD3<Float>(0, 1, 0)

    /// With a Metal device the game draws its own sky and sea; without one it is placed in a room by AR.
    init(device: MTLDevice?) async throws {
        climb = Climb(level)
        if let device { let sky = Lighthouse.skyPicture(); world = Lighthouse(level, open: sky); let s = try await Stage(device: device, light: sky, view: 42); s.renderer.lighting.intensityExponent = 0.15; s.look.exposure = 1.15; s.look.glow = 0.4; s.renderer.entities.append(world.root); stage = s }
        else { world = Lighthouse(level, open: nil) }
        world.update(climb, 0, events: [], view: .init(angle: 0, axis: [0, 1, 0])); say("Climb up and relight the lamp", for: 5)
    }

    func restart() { climb = Climb(level); world.reset(); angle = 0; turnView = 0; say("Climb up and relight the lamp", for: 4); refresh() }
    private func say(_ s: String, for t: Float) { hud.note = s; noteUntil = clock + t }

    /// `forward` is the way the camera looks, flattened and in the level's own directions.
    func advance(_ dt: Float, forward f: SIMD2<Float>, view: simd_quatf) {
        clock += dt; var s = stick, j = jump || keys.contains(" ")
        if keys.contains("a") { s.x -= 1 }; if keys.contains("d") { s.x += 1 }; if keys.contains("w") { s.y += 1 }; if keys.contains("s") { s.y -= 1 }
        if let pad = GCController.current?.extendedGamepad { let p = SIMD2(pad.leftThumbstick.xAxis.value + pad.dpad.xAxis.value, pad.leftThumbstick.yAxis.value + pad.dpad.yAxis.value); if simd_length(p) > 0.15 { s += p }; j = j || pad.buttonA.isPressed; turnView += pad.rightThumbstick.xAxis.value * dt * 2 }
        let l = simd_length(s); if l > 1 { s /= l }
        let move = SIMD2(-f.y, f.x) * s.x + f * s.y
        if let autopilot { climb.advance(dt) { autopilot($0) } } else { climb.advance(dt) { _ in .init(move: move, jump: j) } }
        let events = climb.drainEvents(); for e in events { hear(e); feel(e) }
        world.update(climb, dt, events: events, view: view); refresh()
    }

    private func hear(_ e: Climb.Event) {
        switch e {
        case .jump: sounds.play(.jump); case .puff: sounds.play(.puff); case .land: sounds.play(.land); case .spring: sounds.play(.spring); case .spark: sounds.play(.spark); case .stomp: sounds.play(.stomp); case .hurt: sounds.play(.hurt); case .splash: sounds.play(.splash); case .crumble: sounds.play(.crumble); case .bump: sounds.play(.bump)
        case .ember: sounds.play(.ember); say("Ember \(climb.emberCount) of \(level.embers.count)", for: 2.5)
        case .heart: sounds.play(.lamp); say("Flame restored", for: 2)
        case .lamp: sounds.play(.lamp); say("Lamp lit. You'll come back here.", for: 2.5)
        case .carried: sounds.play(.puff); say("Back to the last lamp", for: 2)
        case .won: sounds.play(.won)
        }
    }

    private func feel(_ e: Climb.Event) {
        let f: Feel? = switch e { case .jump: .jump; case .puff: .puff; case .land: .land; case .spring: .spring; case .spark: .spark; case .ember: .ember; case .heart, .lamp: .lamp; case .stomp: .stomp; case .hurt: .hurt; case .splash: .splash; case .crumble: .crumble; case .bump: .bump; case .won: .won; case .carried: nil }
        if let f { Haptics.shared.play(f) }
    }

    private func refresh() {
        var h = hud; h.sparks = climb.sparkCount; h.hearts = climb.hearts; h.embers = climb.emberCount; h.won = climb.won; h.seconds = Int(climb.won ? climb.finishTime : climb.time); if clock > noteUntil { h.note = nil }
        if h != hud { hud = h }
    }

    // MARK: drawing without AR

    private func moveCamera(_ dt: Float) {
        let p = climb.place, out = simd_length(SIMD2(p.x, p.z)); if climb.won { angle += dt * 0.25 } else if out > 1.3 { let d = atan2(p.x, p.z) - angle; angle += atan2(sin(d), cos(d)) * min(dt * 2.4, 1) }
        let a = angle + turnView, far: Float = climb.won ? 27 : p.y > 14 ? 15.5 : 13.2, up: Float = climb.won ? 1 : 3.1
        let wantEye = SIMD3(sin(a) * far, p.y + up, cos(a) * far), wantAim = climb.won ? SIMD3<Float>(0, 10.5, 0) : SIMD3(p.x * 0.6, p.y + 1.0, p.z * 0.6), k = dt == 0 ? 1 : min(dt * (climb.won ? 1.6 : 6), 1)
        eye += (wantEye - eye) * k; aim += (wantAim - aim) * min(k * 1.3, 1); stage?.camera.look(at: aim, from: eye, relativeTo: nil)
    }

    @discardableResult func draw(to output: MTLTexture, dt: Float, present: MTLDrawable? = nil, finished: (@Sendable () -> Void)? = nil) throws -> MTLCommandBuffer? {
        guard let stage else { return nil }
        let f = aim - eye; advance(dt, forward: simd_normalize(SIMD2(f.x, f.z)), view: stage.camera.orientation); moveCamera(dt); stage.look.exposure += ((climb.won ? 0.36 : 1.15) - stage.look.exposure) * min(dt * 0.9, 1); stage.look.glow = climb.won ? 0.9 : 0.4 // dusk falls as the lamp comes on
        return try stage.draw(to: output, dt: dt, clock: clock, present: present, finished: finished)
    }
}
