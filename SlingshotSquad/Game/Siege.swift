import GameController
import Metal
import Observation
import QuartzCore
import RealityKit
import simd

/// Slingshot Siege: owns the world, the shots and the drawing. The screen only passes in where you point and when you pull.
@MainActor @Observable
final class Siege {
    private(set) var round: Round
    private(set) var pull: Float = 0
    private(set) var index: Int
    var tower: Tower { Tower.all[index] }
    var isLast: Bool { index == Tower.all.count - 1 }
    /// What the next shot is.
    var shot: Tower.Shot? { round.left > 0 ? tower.shots[round.used] : nil }
    @ObservationIgnored var progress = Progress.shared
    private let roof = Rooftop(), bricks = Bricks()
    private let stage: Stage
    private var camera: Entity { stage.camera }
    private let hand = Entity(), pouch = Entity(), fires = (0..<4).map { _ in Fireball() }, dots: [ModelEntity], bands: [ModelEntity]
    @ObservationIgnored private var clock: Float = 0
    @ObservationIgnored private var starts: [Transform] = []
    @ObservationIgnored private var balls: [Ball] = []
    @ObservationIgnored private var blown: Set<Int> = []         // drums that have gone off
    @ObservationIgnored private var fuses: [Int: Float] = [:]    // drums about to, and how long they have left
    @ObservationIgnored private var slow: Float = 0              // real seconds of slow motion left
    @ObservationIgnored private var sinceShot: Float = 9
    @ObservationIgnored private var shake: Float = 0
    @ObservationIgnored private var drag = SIMD2<Float>.zero
    @ObservationIgnored private var yaw: Float = 0
    @ObservationIgnored private var pitch: Float = 0
    @ObservationIgnored private var trigger: Float = 0
    @ObservationIgnored private var recorded = false
    @ObservationIgnored private var ended: Float = 0             // seconds since this go finished
    private struct Ball { let body: ModelEntity, kind: Tower.Shot; var speed: SIMD3<Float>, age: Float = 0 }
    let sling = Slingshot(), sounds = Sounds()

    private static let reach: Float = 2.4, force: Float = 6
    private let gold = Mat.plain([0.95, 0.70, 0.10], 0.3), iron = Mat.plain([0.06, 0.06, 0.08], 0.35, metal: 0.6), blue = Mat.plain([0.10, 0.50, 0.95], 0.3)
    static let eye = SIMD3<Float>(-0.2, 1.65, 2.6)

    init(device: MTLDevice, level index: Int = 0) async throws {
        self.index = index; round = Round(Tower.all[index])
        let around = try await Surroundings.photograph(roof, device: device); roof.finish(reflecting: around)
        stage = try await Stage(device: device, light: around, view: 55); stage.look.exposure = 1.1; stage.renderer.lighting.intensityExponent = 0.5; stage.renderer.entities.append(roof.root)

        func paint(_ c: SIMD3<Float>, _ rough: Float) -> PhysicallyBasedMaterial { var m = PhysicallyBasedMaterial(); m.baseColor = .init(tint: .init(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)); m.roughness = .init(floatLiteral: rough); return m }
        func shine(_ c: SIMD3<Float>, _ p: Float) -> PhysicallyBasedMaterial { var m = paint(.zero, 1); m.emissiveColor = .init(color: .init(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)); m.emissiveIntensity = p; return m }
        let wood = paint([0.34, 0.18, 0.09], 0.5), rubber = paint([0.75, 0.10, 0.22], 0.45), leather = paint([0.12, 0.07, 0.05], 0.7)
        dots = (0..<16).map { ModelEntity(mesh: .generateSphere(radius: 0.026 - Float($0) * 0.0008), materials: [shine([1, 0.85, 0.55], 3)]) }
        bands = (0..<2).map { _ in ModelEntity(mesh: .generateBox(size: [0.018, 0.007, 1], cornerRadius: 0.003), materials: [rubber]) }

        camera.position = Siege.eye
        // the slingshot you hold, fixed to your view
        func stick(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ r: Float) { let s = ModelEntity(mesh: .generateCylinder(height: simd_length(b - a), radius: r), materials: [wood]); s.position = (a + b) / 2; s.orientation = simd_quatf(from: [0, 1, 0], to: simd_normalize(b - a)); hand.addChild(s) }
        stick([0, -0.30, 0], [0, -0.10, 0], 0.017); stick([0, -0.105, 0], [-0.085, 0.02, 0], 0.013); stick([0, -0.105, 0], [0.085, 0.02, 0], 0.013)
        hand.position = [0, -0.13, -0.62]; camera.addChild(hand); bands.forEach { hand.addChild($0) }
        pouch.addChild(ModelEntity(mesh: .generateSphere(radius: 0.030), materials: [gold])); let cup = ModelEntity(mesh: .generateBox(size: [0.055, 0.035, 0.012], cornerRadius: 0.006), materials: [leather]); cup.position.z = 0.028; pouch.addChild(cup); hand.addChild(pouch)
        hand.visit { $0.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        dots.forEach { $0.isEnabled = false; $0.components.set(DynamicLightShadowComponent(castsShadow: false)); roof.root.addChild($0) }
        fires.forEach { roof.root.addChild($0.root) }; build(); aim(x: 0.5, y: 0.5)
    }

    private func build() {
        for e in Array(roof.tower.children) + Array(roof.walls.children) { e.removeFromParent() }
        tower.parts.forEach { roof.tower.addChild(bricks.piece($0)) }; tower.walls.forEach { roof.walls.addChild(bricks.wall($0)) }; starts = roof.tower.children.map(\.transform)
    }

    /// On to the next tower after a win, otherwise this one again.
    func next() { if round.state == .won && !isLast { open(index + 1) } else { restart() } }

    /// Puts up another tower.
    func open(_ i: Int) { guard Tower.all.indices.contains(i) else { return }; index = i; restart() }

    // MARK: what the player does

    /// Where you point on the screen, 0...1 from the top left. Ignored while pulling.
    func aim(x: Float, y: Float) {
        guard pull == 0 else { return }
        yaw = 0.23 + (min(max(x, 0), 1) - 0.5) * 2.1; pitch = -0.03 - (min(max(y, 0), 1) - 0.5) * 0.9
    }

    func stretch(_ d: SIMD2<Float>) {
        guard round.state == .playing, round.left > 0 else { return }; let before = Int(pull * 12); drag = d; pull = max(sling.pull(d), 0.001)
        if Int(pull * 12) > before { Haptics.shared.play(.stretch(pull)) } // little creaks as the band tightens
    }

    /// Controller: right stick looks, R2 pulls, letting R2 go fires.
    private func readPad(_ dt: Float) {
        guard let pad = GCController.current?.extendedGamepad else { return }
        let look = SIMD2(pad.rightThumbstick.xAxis.value, pad.rightThumbstick.yAxis.value); if pull == 0, simd_length(look) > 0.12 { yaw = min(max(yaw + look.x * dt * 1.3, -0.82), 1.28); pitch = min(max(pitch + look.y * dt * 0.9, -0.48), 0.42) }
        let r = pad.rightTrigger.value; if r > trigger { trigger = r; if r > 0.08 { stretch([0, r]); Haptics.shared.trigger(pull: pull) } }
        else if trigger > 0.08, r < trigger - 0.2 || r < 0.05 { release(); trigger = r; Haptics.shared.trigger(pull: nil) } else if trigger <= 0.08 { trigger = r }
        if pad.buttonA.isPressed && ended > 1.2 { next() }
    }

    func release() {
        defer { drag = .zero; pull = 0 }
        guard pull > 0, let v = sling.velocity(yaw: yaw, pitch: pitch, drag: drag), round.fire() else { return }
        Haptics.shared.play(.snap(pull)); sounds.play(.snap)
        let kind = tower.shots[round.used - 1]
        if kind == .triple { let side = simd_normalize(simd_cross(v, [0, 1, 0])), k = simd_length(v) * 0.075; for n in [-1, 0, 1] as [Float] { throwBall(kind, v + side * k * n, radius: 0.17, mass: 9, from: muzzle + side * 0.36 * n) } }
        else { throwBall(kind, v, radius: 0.22, mass: 14, from: muzzle) }
        sinceShot = 0
    }

    private func throwBall(_ kind: Tower.Shot, _ v: SIMD3<Float>, radius r: Float, mass: Float, from p: SIMD3<Float>) {
        let s = ShapeResource.generateSphere(radius: r), b = ModelEntity(mesh: .generateSphere(radius: r), materials: [colour(kind)]); b.position = p; b.components.set(CollisionComponent(shapes: [s]))
        if kind == .bomb { let f = ModelEntity(mesh: .generateSphere(radius: 0.06), materials: [Mat.glow([1, 0.55, 0.15], 8)]); f.position.y = r; b.addChild(f) }
        var body = PhysicsBodyComponent(shapes: [s], mass: mass, material: .generate(friction: 0.5, restitution: 0.25), mode: .dynamic); body.isContinuousCollisionDetectionEnabled = true
        b.components.set(body); b.components.set(PhysicsMotionComponent(linearVelocity: v, angularVelocity: [-9, 0, 0])); roof.root.addChild(b); balls.append(Ball(body: b, kind: kind, speed: v))
    }

    private func colour(_ k: Tower.Shot) -> PhysicallyBasedMaterial { switch k { case .ball: gold; case .triple: blue; case .bomb: iron } }

    /// Fresh pieces rather than moved ones, so nothing is still spinning from last time.
    func restart() {
        balls.forEach { $0.body.removeFromParent() }; balls = []; blown = []; fuses = [:]; slow = 0; recorded = false; build(); round = Round(tower); drag = .zero; pull = 0; sinceShot = 9
    }

    private var muzzle: SIMD3<Float> { Siege.eye + Slingshot.direction(yaw: yaw, pitch: pitch) * 0.7 - [0, 0.12, 0] }

    /// Where the pieces still up are, drums marked. The scripted player in the tests aims with this.
    var standing: [(at: SIMD3<Float>, drum: Bool)] { zip(roof.tower.children, starts).filter { $0.isEnabled && !Round.isDown(start: $1.translation, now: $0.position, tipped: simd_act($0.orientation, [0, 1, 0]).y < 0.6) }.map { ($0.0.position(relativeTo: nil), $0.0.name == "fuel") } }
    /// The sliding steel, if there is any.
    var gate: SIMD3<Float>? { zip(tower.walls, roof.walls.children).first { $0.0.travel != .zero }.map { $0.1.position(relativeTo: nil) } }

    // MARK: each frame

    private func step(_ dt: Float) {
        readPad(dt); clock += dt; sinceShot += dt; shake *= exp(-6 * dt)
        camera.position = Siege.eye + SIMD3(sin(clock * 71), sin(clock * 83), 0) * shake * 0.05
        camera.orientation = simd_quatf(angle: -yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
        let shown: Float = pull > 0.001 ? pull : 0, wobble = pull == 0 ? sin(sinceShot * 60) * exp(-sinceShot * 9) * 0.05 : 0
        pouch.position = [min(max(drag.x, -1), 1) * 0.06 * (shown > 0 ? 1 : 0), 0.012 - shown * 0.05, 0.03 + shown * 0.20 - wobble]; pouch.children[0].isEnabled = round.left > 0 && sinceShot > 0.35; if let shot { (pouch.children[0] as? ModelEntity)?.model?.materials = [colour(shot)] }
        for (b, x) in zip(bands, [-0.085, 0.085] as [Float]) { let a = SIMD3<Float>(x, 0.012, 0), c = pouch.position + [x * 0.3, 0, 0.02], d = c - a; b.position = (a + c) / 2; b.orientation = simd_quatf(from: [0, 0, 1], to: simd_normalize(d)); b.scale = [1 - shown * 0.35, 1, simd_length(d)] }
        let v = pull > 0 ? sling.velocity(yaw: yaw, pitch: pitch, drag: drag) : nil
        for (d, p) in zip(dots, Slingshot.path(from: muzzle, velocity: v ?? .zero, step: 0.045, count: dots.count)) { d.isEnabled = v != nil && p.y > 0; d.position = p }

        for (w, e) in zip(tower.walls, roof.walls.children) where w.travel != .zero { e.position = w.position(at: clock) }
        for i in balls.indices { // a bomb goes off when anything changes its flight
            let now = balls[i].body.components[PhysicsMotionComponent.self]?.linearVelocity ?? .zero; balls[i].age += dt
            if balls[i].kind == .bomb, balls[i].age > 0.05, simd_distance(now, balls[i].speed - [0, 9.81 * dt, 0]) > 1.5 { blast(at: balls[i].body.position, 0.85); balls[i].body.position.y = -99 }; balls[i].speed = now
        }
        let pieces = Array(roof.tower.children); var down = 0, moving = false
        for (i, (p, s)) in zip(pieces, starts).enumerated() {
            if blown.contains(i) || Round.isDown(start: s.translation, now: p.position, tipped: simd_act(p.orientation, [0, 1, 0]).y < 0.6) { down += 1 }
            if p.position.y < -40 { p.isEnabled = false } else if p.isEnabled, let m = p.components[PhysicsMotionComponent.self], simd_length(m.linearVelocity) > 0.15 { moving = true }
            guard p.name == "fuel", !blown.contains(i), round.used > 0 else { continue }
            if let left = fuses[i] { fuses[i] = left - dt; if left <= dt { blown.insert(i); p.isEnabled = false; blast(at: p.position(relativeTo: nil), 1) } } else if simd_length(p.position - s.translation) > 0.05 { fuses[i] = 0.02 }
        }
        balls.removeAll { if $0.body.position.y < -40 { $0.body.removeFromParent(); return true }; return false }
        if down > round.down && shake < 0.5 { Haptics.shared.play(.hit); sounds.play(.knock) }
        let playing = round.state == .playing; round.update(down: down, settled: sinceShot > 2.5 && fuses.count == blown.count && (!moving || sinceShot > 8))
        if playing && round.state == .won && !recorded { recorded = true; progress.finished(.siege, index, marks: round.stars); sounds.play(.won); Haptics.shared.play(.won) }
        ended = round.state == .playing ? 0 : ended + dt
        if isLast, round.state == .won, ended > 0.8, ended < 7, Int(ended * 2) != Int((ended - dt) * 2), let f = fires.first(where: { !$0.busy }) { f.start(at: [Float.random(in: -5...7), Float.random(in: 4...7), -13], power: 1.6); if Int(ended * 2) % 2 == 0 { sounds.play(.boom) } } // fireworks for the last tower
        fires.forEach { $0.update(dt, facing: camera.orientation) }
    }

    /// Something goes off: everything near is thrown outwards and other drums close by catch.
    private func blast(at: SIMD3<Float>, _ power: Float) {
        Haptics.shared.play(.boom); sounds.play(.boom); shake = 1; slow = 0.55; (fires.first { !$0.busy } ?? fires[0]).start(at: at, power: power); let reach = Siege.reach * power
        for (i, p) in roof.tower.children.enumerated() where p.name == "fuel" && !blown.contains(i) && fuses[i] == nil && simd_length(p.position(relativeTo: nil) - at) < reach { fuses[i] = 0.14 }
        for p in Array(roof.tower.children) + balls.map(\.body) { guard p.isEnabled, let e = p as? ModelEntity, let m = e.physicsBody?.massProperties.mass else { continue }
            let d = e.position(relativeTo: nil) - at, r = simd_length(d), away = r > 0.05 ? d / r : [0, 1, 0]; if r > reach { continue }
            e.applyLinearImpulse((away + [0, 0.55, 0]) * m * Siege.force * power * (1 - r / reach), relativeTo: nil); e.applyAngularImpulse(simd_cross(away, [0, 1, 0]) * m * 0.25, relativeTo: nil) }
    }

    /// Moves the world on by `dt` and draws it. `output` must be writable from a compute shader.
    @discardableResult func draw(to output: MTLTexture, dt: Float, present: MTLDrawable? = nil, finished: (@Sendable () -> Void)? = nil) throws -> MTLCommandBuffer {
        slow = max(slow - dt, 0); let dt = dt * (slow > 0 ? 0.35 : 1); step(dt); return try stage.draw(to: output, dt: dt, clock: clock, present: present, finished: finished)
    }
}
