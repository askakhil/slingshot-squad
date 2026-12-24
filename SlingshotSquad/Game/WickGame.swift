import GameController
import Metal
import Observation
import RealityKit
import simd

/// Wick and the Lighthouse: joins the rules, the picture, the sounds and whatever you are holding.
@MainActor @Observable
final class WickGame {
    struct Hud: Equatable { var sparks = 0, hearts = 3, embers = 0, won = false, seconds = 0, note: String?, boss: Int? } // boss is how many hits it has left, once it has seen you
    private(set) var hud = Hud()
    private(set) var index: Int
    private(set) var loading = false
    var level: Level { Level.all[index] }
    var isLast: Bool { index == Level.all.count - 1 }
    @ObservationIgnored let root = Entity()                                  // the world hangs from this, on its own stage or in a room
    @ObservationIgnored private(set) var world: Lighthouse
    @ObservationIgnored var progress = Progress.shared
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
    init(device: MTLDevice?, level index: Int = 0) async throws {
        self.index = index; let level = Level.all[index], weather = Weather(level.look); climb = Climb(level)
        if let device { let sky = weather.picture(); world = Lighthouse(level, open: sky); let s = try await Stage(device: device, light: sky, view: 42); s.renderer.lighting.intensityExponent = 0.15; s.look.exposure = weather.exposure; s.look.glow = 0.4; s.renderer.entities.append(root); stage = s }
        else { world = Lighthouse(level, open: nil) }
        root.addChild(world.root); begin()
    }

    /// Moves on to another lighthouse in the same place, so in a room it stays where you put it.
    func open(_ i: Int) async throws {
        guard !loading, Level.all.indices.contains(i) else { return }; loading = true; defer { loading = false }; try? await Task.sleep(for: .milliseconds(80)) // let the loading message appear
        let level = Level.all[i], weather = Weather(level.look), sky = stage == nil ? nil : weather.picture(); let next = Lighthouse(level, open: sky)
        if let stage, let sky { stage.renderer.lighting.resource = try await EnvironmentResource(equirectangular: sky); stage.look.exposure = weather.exposure }
        world.root.removeFromParent(); world = next; root.addChild(next.root); index = i; climb = Climb(level); recorded = false; begin()
    }

    private func begin() { angle = 0; turnView = 0; eye = [0, 4, 17]; aim = [0, 1, 0]; keys = []; stick = .zero; jump = false; world.update(climb, 0, events: [], view: .init(angle: 0, axis: [0, 1, 0])); say("\(level.name). \(level.hint)", for: 5); refresh() }

    func restart() { climb = Climb(level); world.reset(); recorded = false; begin() }
    @ObservationIgnored private var recorded = false
    @ObservationIgnored private var sinceWon: Float = 0

    /// On to the next lighthouse, or this one again after the last.
    func next() { if isLast { restart() } else { let i = index + 1; Task { try? await open(i) } } }
    private func say(_ s: String, for t: Float) { hud.note = s; noteUntil = clock + t }

    /// `forward` is the way the camera looks, flattened and in the level's own directions.
    func advance(_ dt: Float, forward f: SIMD2<Float>, view: simd_quatf) {
        guard !loading else { return }; clock += dt; var s = stick, j = jump || keys.contains(" ")
        if keys.contains("a") { s.x -= 1 }; if keys.contains("d") { s.x += 1 }; if keys.contains("w") { s.y += 1 }; if keys.contains("s") { s.y -= 1 }
        if let pad = GCController.current?.extendedGamepad { let p = SIMD2(pad.leftThumbstick.xAxis.value + pad.dpad.xAxis.value, pad.leftThumbstick.yAxis.value + pad.dpad.yAxis.value); if simd_length(p) > 0.15 { s += p }; j = j || pad.buttonA.isPressed; turnView += pad.rightThumbstick.xAxis.value * dt * 2 }
        let l = simd_length(s); if l > 1 { s /= l }
        let move = SIMD2(-f.y, f.x) * s.x + f * s.y
        if let autopilot { climb.advance(dt) { autopilot($0) } } else { climb.advance(dt) { _ in .init(move: move, jump: j) } }
        sinceWon = climb.won ? sinceWon + dt : 0; if sinceWon > 1.5, GCController.current?.extendedGamepad?.buttonA.isPressed == true { next(); return }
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
        case .won: sounds.play(.won); if !recorded { recorded = true; progress.finished(.wick, index, marks: climb.emberCount, seconds: Int(climb.finishTime)) }
        case .slam: sounds.play(.boom)
        case .bossHit(let n): sounds.play(.stomp); sounds.play(.bump); say(n == 1 ? "Two more!" : "One more!", for: 2)
        case .bossDown: sounds.play(.stomp); sounds.play(.ember); say("The way is clear. Light the lamp!", for: 6)
        }
    }

    private func feel(_ e: Climb.Event) {
        let f: Feel? = switch e { case .jump: .jump; case .puff: .puff; case .land: .land; case .spring: .spring; case .spark: .spark; case .ember: .ember; case .heart, .lamp: .lamp; case .stomp: .stomp; case .hurt: .hurt; case .splash: .splash; case .crumble: .crumble; case .bump: .bump; case .won: .won; case .slam: .hit; case .bossHit: .stomp; case .bossDown: .boom; case .carried: nil }
        if let f { Haptics.shared.play(f) }
    }

    private func refresh() {
        var h = hud; h.sparks = climb.sparkCount; h.hearts = climb.hearts; h.embers = climb.emberCount; h.won = climb.won; h.seconds = Int(climb.won ? climb.finishTime : climb.time); if clock > noteUntil || climb.won { h.note = nil }
        let foe = climb.boss.flatMap { $0.awake && $0.alive ? 3 - $0.hits : nil }; if foe != nil && hud.boss == nil && climb.boss?.hits == 0 { h.note = "The Great Snuffer! Jump its rings, then land on its head"; noteUntil = clock + 5 }; h.boss = foe
        if h != hud { hud = h }
    }

    // MARK: drawing without AR

    private func moveCamera(_ dt: Float) {
        let p = climb.place, out = simd_length(SIMD2(p.x, p.z)); if climb.won { angle += dt * 0.25 } else if out > 1.3 { let d = atan2(p.x, p.z) - angle; angle += atan2(sin(d), cos(d)) * min(dt * 2.4, 1) }
        let a = angle + turnView, far: Float = climb.won ? 13 + level.height : p.y > level.height ? 12.5 + level.balcony : 13.2, up: Float = climb.won ? 1 : 3.1
        let wantEye = SIMD3(sin(a) * far, p.y + up, cos(a) * far), wantAim = climb.won ? SIMD3<Float>(0, level.height * 0.75, 0) : SIMD3(p.x * 0.6, p.y + 1.0, p.z * 0.6), k = dt == 0 ? 1 : min(dt * (climb.won ? 1.6 : 6), 1)
        eye += (wantEye - eye) * k; aim += (wantAim - aim) * min(k * 1.3, 1); let q = world.shake * 0.12; stage?.camera.look(at: aim, from: eye + [sin(clock * 71) * q, sin(clock * 83) * q, 0], relativeTo: nil)
    }

    @discardableResult func draw(to output: MTLTexture, dt: Float, present: MTLDrawable? = nil, finished: (@Sendable () -> Void)? = nil) throws -> MTLCommandBuffer? {
        guard let stage else { return nil }
        let f = aim - eye, weather = Weather(level.look); advance(dt, forward: simd_normalize(SIMD2(f.x, f.z)), view: stage.camera.orientation); moveCamera(dt); stage.look.exposure += ((climb.won ? weather.ending : weather.exposure) - stage.look.exposure) * min(dt * 0.9, 1); stage.look.glow = climb.won ? 0.9 : 0.4 // dusk falls as the lamp comes on
        return try stage.draw(to: output, dt: dt, clock: clock, present: present, finished: finished)
    }
}
