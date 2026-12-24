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
    private let roof = Rooftop()
    private let stage: Stage
    private var camera: Entity { stage.camera }
    private let hand = Entity(), pouch = Entity(), flash = Entity(), dots: [ModelEntity], bands: [ModelEntity]
    @ObservationIgnored private var clock: Float = 0
    @ObservationIgnored private var starts: [Transform] = []
    @ObservationIgnored private var balls: [ModelEntity] = []
    @ObservationIgnored private var fuelGone = false
    @ObservationIgnored private var flashAge: Float = 9
    @ObservationIgnored private var sinceShot: Float = 9
    @ObservationIgnored private var shake: Float = 0
    @ObservationIgnored private var drag = SIMD2<Float>.zero
    @ObservationIgnored private var yaw: Float = 0
    @ObservationIgnored private var pitch: Float = 0
    @ObservationIgnored private var trigger: Float = 0
    @ObservationIgnored private var wasGone = false
    let sling = Slingshot(), sounds = Sounds()

    private let smoke = Paint.texture(256, 256, .raw) { u, v in
        let d = SIMD2(u - 0.5, v - 0.5) * 2, r = simd_length(d), n = Paint.clouds(u * 5, v * 5, period: 5, octaves: 4, seed: 61)
        return SIMD4(repeating: (1 - smooth(0.25, 0.95, r + (n - 0.47) * 1.3)) * (1 - smooth(0.8, 1, r)))
    }
    private static let puffs = 26, reach: Float = 2.4, force: Float = 6
    static let eye = SIMD3<Float>(-0.2, 1.65, 2.6)

    init(device: MTLDevice) async throws {
        let around = try await Surroundings.photograph(roof, device: device); roof.finish(reflecting: around)
        stage = try await Stage(device: device, light: around, view: 55); stage.look.exposure = 1.1; stage.renderer.lighting.intensityExponent = 0.5; stage.renderer.entities.append(roof.root)
        round = Round(pieces: roof.tower.children.count); starts = roof.tower.children.map(\.transform)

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
        pouch.addChild(ModelEntity(mesh: .generateSphere(radius: 0.030), materials: [paint([0.95, 0.70, 0.10], 0.3)])); let cup = ModelEntity(mesh: .generateBox(size: [0.055, 0.035, 0.012], cornerRadius: 0.006), materials: [leather]); cup.position.z = 0.028; pouch.addChild(cup); hand.addChild(pouch)
        hand.visit { $0.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        dots.forEach { $0.isEnabled = false; $0.components.set(DynamicLightShadowComponent(castsShadow: false)); roof.root.addChild($0) }
        let puff = MeshResource.generatePlane(width: 2, height: 2) // a fireball is a bunch of puffs that fly out, cool down and thin away
        for _ in 0..<Siege.puffs { let e = ModelEntity(mesh: puff, materials: [shine([1, 0.5, 0.15], 6)]); e.components.set(DynamicLightShadowComponent(castsShadow: false)); flash.addChild(e) }; flash.isEnabled = false
        let l = Entity(); l.components.set(PointLightComponent(color: .orange, intensity: 260000, attenuationRadius: 14)); flash.addChild(l); roof.root.addChild(flash)
        aim(x: 0.5, y: 0.5)
    }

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
        if pad.buttonA.isPressed && round.state != .playing { restart() }
    }

    func release() {
        defer { drag = .zero; pull = 0 }
        guard pull > 0, let v = sling.velocity(yaw: yaw, pitch: pitch, drag: drag), round.fire() else { return }
        Haptics.shared.play(.snap(pull)); sounds.play(.snap)
        let s = ShapeResource.generateSphere(radius: 0.22), b = ModelEntity(mesh: .generateSphere(radius: 0.22), materials: [(pouch.children[0] as! ModelEntity).model!.materials[0]])
        b.position = muzzle; b.components.set(CollisionComponent(shapes: [s])); var body = PhysicsBodyComponent(shapes: [s], mass: 14, material: .generate(friction: 0.5, restitution: 0.25), mode: .dynamic); body.isContinuousCollisionDetectionEnabled = true
        b.components.set(body); b.components.set(PhysicsMotionComponent(linearVelocity: v, angularVelocity: [-9, 0, 0])); roof.root.addChild(b); balls.append(b); sinceShot = 0
    }

    func restart() {
        for (p, t) in zip(roof.tower.children, starts) { p.isEnabled = true; p.transform = t; p.components.set(PhysicsMotionComponent()) }
        balls.forEach { $0.removeFromParent() }; balls = []; fuelGone = false; round = Round(pieces: starts.count); drag = .zero; pull = 0; sinceShot = 9
    }

    private var muzzle: SIMD3<Float> { Siege.eye + Slingshot.direction(yaw: yaw, pitch: pitch) * 0.7 - [0, 0.12, 0] }

    // MARK: each frame

    private func step(_ dt: Float) {
        readPad(dt); clock += dt; sinceShot += dt; flashAge += dt; shake *= exp(-6 * dt)
        camera.position = Siege.eye + SIMD3(sin(clock * 71), sin(clock * 83), 0) * shake * 0.05
        camera.orientation = simd_quatf(angle: -yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
        let shown: Float = pull > 0.001 ? pull : 0, wobble = pull == 0 ? sin(sinceShot * 60) * exp(-sinceShot * 9) * 0.05 : 0
        pouch.position = [min(max(drag.x, -1), 1) * 0.06 * (shown > 0 ? 1 : 0), 0.012 - shown * 0.05, 0.03 + shown * 0.20 - wobble]; pouch.children[0].isEnabled = round.left > 0 && sinceShot > 0.35
        for (b, x) in zip(bands, [-0.085, 0.085] as [Float]) { let a = SIMD3<Float>(x, 0.012, 0), c = pouch.position + [x * 0.3, 0, 0.02], d = c - a; b.position = (a + c) / 2; b.orientation = simd_quatf(from: [0, 0, 1], to: simd_normalize(d)); b.scale = [1 - shown * 0.35, 1, simd_length(d)] }
        let v = pull > 0 ? sling.velocity(yaw: yaw, pitch: pitch, drag: drag) : nil
        for (d, p) in zip(dots, Slingshot.path(from: muzzle, velocity: v ?? .zero, step: 0.045, count: dots.count)) { d.isEnabled = v != nil && p.y > 0; d.position = p }

        let pieces = Array(roof.tower.children); var down = 0, moving = false
        for (p, s) in zip(pieces, starts) {
            if Round.isDown(start: s.translation, now: p.position) { down += 1 }
            if p.position.y < -40 { p.isEnabled = false } else if let m = p.components[PhysicsMotionComponent.self], simd_length(m.linearVelocity) > 0.15 { moving = true }
            if p.name == "fuel", !fuelGone, simd_length(p.position - s.translation) > 0.05, sinceShot < 4 { explode(p) }
        }
        balls.removeAll { if $0.position.y < -40 { $0.removeFromParent(); return true }; return false }
        if down > round.down && fuelGone == wasGone { Haptics.shared.play(.hit); sounds.play(.knock) }; wasGone = fuelGone
        round.update(down: down, settled: sinceShot > 2.5 && (!moving || sinceShot > 8))
        flash.isEnabled = flashAge < 1.3
        if flash.isEnabled { burn(flashAge) }
    }

    private func burn(_ t: Float) {
        for i in 0..<Siege.puffs {
            guard let e = flash.children[i] as? ModelEntity, var m = e.model?.materials.first as? PhysicallyBasedMaterial else { continue }
            let r = { (k: Int) in Paint.hash(i, k, 77) }, a = r(1) * 2 * .pi, up = r(2) * 1.5 - 0.35, out = simd_normalize(SIMD3(cos(a), up, sin(a))) * (0.35 + r(3) * 1.25), life = 0.55 + r(4) * 0.75, k = min(t / life, 1), hot = exp(-t * (3 + r(6) * 3))
            e.position = out * 0.8 * (1 - exp(-t * 6)) + [0, t * t * 0.9, 0]; e.scale = SIMD3(repeating: (0.28 + r(5) * 0.42) * (0.45 + 1.4 * sqrt(k))); e.orientation = camera.orientation * simd_quatf(angle: r(7) * 6.28 + t * (r(8) - 0.5), axis: [0, 0, 1])
            m.emissiveColor = .init(color: .init(red: 1, green: CGFloat(0.20 + 0.36 * hot), blue: CGFloat(0.03 + 0.12 * hot * hot), alpha: 1)); m.emissiveIntensity = 7 * hot; m.baseColor = .init(tint: .init(red: 0.10, green: 0.08, blue: 0.09, alpha: 1))
            m.blending = .transparent(opacity: .init(scale: (1 - k) * 0.9, texture: .init(smoke))); e.model?.materials = [m]
        }
        flash.children[Siege.puffs].components[PointLightComponent.self]?.intensity = 260000 * exp(-t * 7)
    }

    /// The red drum goes off when something knocks it.
    private func explode(_ drum: Entity) {
        Haptics.shared.play(.boom); sounds.play(.boom); fuelGone = true; flashAge = 0; shake = 1; let at = drum.position(relativeTo: nil); flash.position = at
        for p in Array(roof.tower.children) + balls { guard let e = p as? ModelEntity, let m = e.physicsBody?.massProperties.mass else { continue }
            let d = e.position(relativeTo: nil) - at, r = simd_length(d), away = r > 0.05 ? d / r : [0, 1, 0]; if r > Siege.reach { continue }
            e.applyLinearImpulse((away + [0, 0.55, 0]) * m * Siege.force * (1 - r / Siege.reach), relativeTo: nil); e.applyAngularImpulse(simd_cross(away, [0, 1, 0]) * m * 0.25, relativeTo: nil) }
    }

    /// Moves the world on by `dt` and draws it. `output` must be writable from a compute shader.
    @discardableResult func draw(to output: MTLTexture, dt: Float, present: MTLDrawable? = nil, finished: (@Sendable () -> Void)? = nil) throws -> MTLCommandBuffer {
        step(dt); return try stage.draw(to: output, dt: dt, clock: clock, present: present, finished: finished)
    }
}
