import CoreGraphics
import RealityKit
import simd

/// Builds towers: turns the plain list in `Tower` into things that fall over.
@MainActor
final class Bricks {
    private let crate: PhysicallyBasedMaterial, plank: PhysicallyBasedMaterial, red: PhysicallyBasedMaterial, teal: PhysicallyBasedMaterial, stone: PhysicallyBasedMaterial, steel: PhysicallyBasedMaterial, stripe: PhysicallyBasedMaterial
    private var cubes: [Float: MeshResource] = [:]

    init() {
        let grain = Paint.normals(512, strength: 1.6) { u, v in Paint.noise(u * 6, v * 90, period: 90, seed: 7) * 0.7 + smooth(0, 0.03, abs((v * 5).truncatingRemainder(dividingBy: 1) - 0.5)) * 0.8 }
        let board = Paint.texture(512, 512, .color) { u, v in let g = Paint.noise(u * 5, v * 80, period: 80, seed: 7), gap = smooth(0, 0.025, abs((v * 5).truncatingRemainder(dividingBy: 1) - 0.5)), edge = min(min(u, 1 - u), min(v, 1 - v)), rim = 1 - smooth(0.085, 0.095, edge); return SIMD4(mix([0.40, 0.22, 0.11], [0.68, 0.43, 0.23], g) * (0.3 + 0.7 * max(gap, rim)) * (rim > 0.5 ? 0.82 : 1), 1) }
        var c = PhysicallyBasedMaterial(); c.baseColor = .init(texture: .init(board)); c.normal = .init(texture: .init(grain)); c.roughness = 0.62; crate = c
        var p = Mat.plain([0.50, 0.33, 0.20], 0.6); p.normal = .init(texture: .init(grain)); plank = p
        red = Mat.plain([0.75, 0.16, 0.12], 0.34, metal: 0.2); teal = Mat.plain([0.06, 0.42, 0.45], 0.36, metal: 0.2); stone = Mat.plain([0.62, 0.55, 0.52], 0.7); steel = Mat.plain([0.42, 0.45, 0.52], 0.28, metal: 0.9)
        var s = PhysicallyBasedMaterial(); s.baseColor = .init(texture: .init(Paint.texture(256, 32, .color) { u, v in let k = (u * 12 + v * 1.0).truncatingRemainder(dividingBy: 1); return SIMD4(k < 0.5 ? SIMD3<Float>(1, 0.68, 0.10) : SIMD3<Float>(0.07, 0.07, 0.09), 1) })); s.roughness = 0.5; stripe = s
    }

    func piece(_ p: Tower.Part) -> ModelEntity {
        let mesh: MeshResource, m: PhysicallyBasedMaterial, size: SIMD3<Float>, kg: Float
        switch p.piece {
        case .crate(let a): mesh = cubes[a] ?? .generateBox(size: a, cornerRadius: 0.012); cubes[a] = mesh; m = crate; size = [a, a, a]; kg = 6
        case .beam(let l): size = [l, 0.09, 0.7]; mesh = .generateBox(size: size, cornerRadius: 0.01); m = plank; kg = 5
        case .barrel, .fuel: size = [0.42, 0.8, 0.42]; mesh = .generateCylinder(height: 0.8, radius: 0.27); kg = 9; if case .fuel = p.piece { m = red } else { m = teal }
        case .pillar: size = [0.32, 1.2, 0.32]; mesh = .generateCylinder(height: 1.2, radius: 0.18); m = stone; kg = 10
        }
        let e = ModelEntity(mesh: mesh, materials: [m]), s = ShapeResource.generateBox(size: size); e.position = p.at; e.orientation = simd_quatf(angle: p.turn, axis: [0, 1, 0]); if case .fuel = p.piece { e.name = "fuel" }
        e.components.set(CollisionComponent(shapes: [s])); e.components.set(PhysicsBodyComponent(shapes: [s], mass: kg, material: .generate(friction: 0.5, restitution: 0.08), mode: .dynamic)); return e
    }

    func wall(_ w: Tower.Wall) -> ModelEntity {
        let e = ModelEntity(mesh: .generateBox(size: w.size, cornerRadius: 0.02), materials: [steel]), s = ShapeResource.generateBox(size: w.size); e.position = w.at
        for y in [-1, 1] as [Float] { let b = ModelEntity(mesh: .generateBox(size: [w.size.x * 0.98, 0.10, w.size.z + 0.02]), materials: [stripe]); b.position.y = y * (w.size.y / 2 - 0.12); e.addChild(b) }
        e.components.set(CollisionComponent(shapes: [s])); e.components.set(PhysicsBodyComponent(shapes: [s], mass: 500, material: .generate(friction: 0.4, restitution: 0.5), mode: w.travel == .zero ? .static : .kinematic)); return e
    }
}

/// A fireball: puffs that fly out, cool down and thin away, with a light in the middle.
@MainActor
final class Fireball {
    let root = Entity()
    private var age: Float = 9, power: Float = 1
    private static let puffs = 26
    private static let smoke = Paint.texture(256, 256, .raw) { u, v in
        let d = SIMD2(u - 0.5, v - 0.5) * 2, r = simd_length(d), n = Paint.clouds(u * 5, v * 5, period: 5, octaves: 4, seed: 61)
        return SIMD4(repeating: (1 - smooth(0.25, 0.95, r + (n - 0.47) * 1.3)) * (1 - smooth(0.8, 1, r)))
    }
    var busy: Bool { age < 1.3 }

    init() {
        let puff = MeshResource.generatePlane(width: 2, height: 2), m = Mat.glow([1, 0.5, 0.15], 6)
        for _ in 0..<Fireball.puffs { let e = ModelEntity(mesh: puff, materials: [m]); e.components.set(DynamicLightShadowComponent(castsShadow: false)); root.addChild(e) }
        let l = Entity(); l.components.set(PointLightComponent(color: .orange, intensity: 260000, attenuationRadius: 14)); root.addChild(l); root.isEnabled = false
    }

    func start(at p: SIMD3<Float>, power k: Float) { root.position = p; root.scale = SIMD3(repeating: k); power = k; age = 0 }

    func update(_ dt: Float, facing: simd_quatf) {
        age += dt; root.isEnabled = busy; guard busy else { return }; let t = age
        for i in 0..<Fireball.puffs {
            guard let e = root.children[i] as? ModelEntity, var m = e.model?.materials.first as? PhysicallyBasedMaterial else { continue }
            let r = { (k: Int) in Paint.hash(i, k, 77) }, a = r(1) * 2 * .pi, up = r(2) * 1.5 - 0.35, out = simd_normalize(SIMD3(cos(a), up, sin(a))) * (0.35 + r(3) * 1.25), life = 0.55 + r(4) * 0.75, k = min(t / life, 1), hot = exp(-t * (3 + r(6) * 3))
            e.position = out * 0.8 * (1 - exp(-t * 6)) + [0, t * t * 0.9, 0]; e.scale = SIMD3(repeating: (0.28 + r(5) * 0.42) * (0.45 + 1.4 * sqrt(k))); e.orientation = facing * simd_quatf(angle: r(7) * 6.28 + t * (r(8) - 0.5), axis: [0, 0, 1])
            m.emissiveColor = .init(color: .init(red: 1, green: CGFloat(0.20 + 0.36 * hot), blue: CGFloat(0.03 + 0.12 * hot * hot), alpha: 1)); m.emissiveIntensity = 7 * hot; m.baseColor = .init(tint: .init(red: 0.10, green: 0.08, blue: 0.09, alpha: 1))
            m.blending = .transparent(opacity: .init(scale: (1 - k) * 0.9, texture: .init(Fireball.smoke))); e.model?.materials = [m]
        }
        root.children[Fireball.puffs].components[PointLightComponent.self]?.intensity = 260000 * power * exp(-t * 7)
    }
}
