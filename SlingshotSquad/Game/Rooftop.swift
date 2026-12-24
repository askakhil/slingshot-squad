import CoreGraphics
import CoreText
import Foundation
import RealityKit
import simd
#if os(macOS)
import AppKit
typealias Tint = NSColor
#else
import UIKit
typealias Tint = UIColor
#endif

/// The first arena: a wet rooftop over a beach city, a few minutes before the sun is gone.
/// Metres, y up. The player stands at the centre and the sea is towards -z.
@MainActor
struct Rooftop {
    let root = Entity()
    let tower = Entity()
    let backdrop = Entity() // sky, sea and city: far enough away to be photographed once for reflections
    private var deck = Entity()
    let sky: CGImage
    static let sun = simd_normalize(SIMD3<Float>(0.42, 0.115, -1))
    static let half: Float = 9

    static func skyColour(_ d: SIMD3<Float>) -> SIMD3<Float> {
        let up = d.y, toSun = max(simd_dot(d, sun), 0), flat = simd_normalize(SIMD2(d.x, d.z)), side = simd_dot(flat, simd_normalize(SIMD2(sun.x, sun.z))) * 0.5 + 0.5
        let low = mix([0.50, 0.33, 0.47], [1.0, 0.56, 0.33], side * side), mid = mix([0.29, 0.24, 0.46], [0.80, 0.38, 0.47], side), high = SIMD3<Float>(0.115, 0.135, 0.33)
        var c = mix(low, mid, smooth(0.0, 0.24, up)); c = mix(c, high, smooth(0.14, 0.85, up))
        if up > 0.01 {
            let p = SIMD2(d.x, d.z) / (up + 0.16), a = Paint.clouds(p.x * 0.55 + 40, p.y * 1.5 + 40, period: 256, seed: 3), b = Paint.clouds(p.x * 1.7 + 9, p.y * 4.2 + 9, period: 256, seed: 8)
            let k = smooth(0.47, 0.72, a * 0.72 + b * 0.28) * smooth(0.02, 0.12, up)
            c = mix(c, mix([0.36, 0.25, 0.44], [1.0, 0.58, 0.44], pow(side, 1.6) * (1 - smooth(0.2, 0.9, up) * 0.6)), k * 0.8)
        }
        c = mix(c, [1.0, 0.60, 0.30], pow(toSun, 14) * 0.55); c = mix(c, [1.0, 0.78, 0.46], pow(toSun, 160) * 0.8)
        return up < 0 ? mix(low, [0.10, 0.09, 0.16], smooth(0.02, 0.25, -up)) : c
    }

    init() {
        sky = Paint.image(2048, 1024) { u, v in
            let a = (u - 0.5) * 2 * Float.pi, e = (0.5 - v) * Float.pi
            return SIMD4(Rooftop.skyColour([sin(a) * cos(e), sin(e), -cos(a) * cos(e)]), 1)
        }
        addSky(); addLights(); addCity(to: backdrop); root.addChild(backdrop)
        backdrop.visit { $0.components.set(DynamicLightShadowComponent(castsShadow: false)) } // or the sun's own disc would shade the roof
        addDeck(to: deck); addNeon(to: deck); deck = Merge.flatten(deck); root.addChild(deck)
        addTower(); root.addChild(tower)
    }

    /// Call once, with a picture of the backdrop taken all the way round from the centre of the roof. The wet floor then shows it,
    /// along with an upside-down copy of the things on the roof, which is where a real reflection would put them.
    func finish(reflecting around: CGImage) {
        let mirror = deck.clone(recursive: true); mirror.scale = [1, -1, 1]
        mirror.visit { $0.components.remove(PointLightComponent.self); $0.components.set(DynamicLightShadowComponent(castsShadow: false)) }; root.addChild(mirror)
        let h = Rooftop.half, eye = SIMD3<Float>(0, 1.7, 0), n = 48
        var m = UnlitMaterial(applyPostProcessToneMap: false); m.color = .init(texture: .init(try! TextureResource(image: around, options: .init(semantic: .color)))); m.faceCulling = .none
        for (o, a, b) in [([-h, 0, -h], [2 * h, 0, 0], [0, -9, 0]), ([-h, 0, h], [2 * h, 0, 0], [0, -9, 0]), ([-h, 0, -h], [0, 0, 2 * h], [0, -9, 0]), ([h, 0, -h], [0, 0, 2 * h], [0, -9, 0]), ([-h, -9, -h], [2 * h, 0, 0], [0, 0, 2 * h])] as [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] {
            var p: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = []
            for j in 0..<n { for i in 0..<n {
                let k = UInt32(p.count); var quad: [SIMD2<Float>] = []
                for (x, y) in [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)] {
                    let q = o + a * Float(x) / Float(n) + b * Float(y) / Float(n), d = simd_normalize((q - eye) * [1, -1, 1])
                    p.append(q); quad.append([atan2(d.x, -d.z) / (2 * .pi) + 0.5, 0.5 + asin(d.y) / .pi])
                }
                if quad.map(\.x).max()! - quad.map(\.x).min()! > 0.5 { quad = quad.map { $0.x < 0.5 ? [$0.x + 1, $0.y] : $0 } }
                t += quad; ix += [k, k + 1, k + 2, k, k + 2, k + 3]
            } }
            var d = MeshDescriptor(); d.positions = .init(p); d.textureCoordinates = .init(t); d.primitives = .triangles(ix); root.addChild(ModelEntity(mesh: try! .generate(from: [d]), materials: [m]))
        }
        addFloor()
    }

    // MARK: sky and light

    private func addSky() {
        var m = UnlitMaterial(); m.color = .init(texture: .init(try! TextureResource(image: sky, options: .init(semantic: .color))))
        m.faceCulling = .none
        var d = MeshDescriptor(); let nu = 64, nv = 32
        var p: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = []
        for j in 0...nv { for i in 0...nu {
            let u = Float(i) / Float(nu), v = Float(j) / Float(nv), a = (u - 0.5) * 2 * Float.pi, e = (0.5 - v) * Float.pi
            p.append(SIMD3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)) * 4000); t.append([u, 1 - v])
            if i < nu && j < nv { let k = UInt32(j * (nu + 1) + i), n = UInt32(nu + 1); ix += [k, k + 1, k + n, k + 1, k + n + 1, k + n] }
        } }
        d.positions = .init(p); d.textureCoordinates = .init(t); d.primitives = .triangles(ix)
        backdrop.addChild(ModelEntity(mesh: try! .generate(from: [d]), materials: [m]))
        let disc = ModelEntity(mesh: .generateSphere(radius: 74), materials: [glow([1, 0.56, 0.22], 14)]); disc.position = Rooftop.sun * 3700; backdrop.addChild(disc)
    }

    private func addLights() {
        let s = Entity(); s.components.set(DirectionalLightComponent(color: .init(red: 1, green: 0.62, blue: 0.36, alpha: 1), intensity: 5200))
        s.components.set(DirectionalLightComponent.Shadow(maximumDistance: 34, depthBias: 2.5)); s.look(at: .zero, from: Rooftop.sun * 20, relativeTo: nil); root.addChild(s)
    }

    /// Something that shines. Power above 1 blooms.
    private func glow(_ c: SIMD3<Float>, _ power: Float) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial(); m.baseColor = .init(tint: .black); m.roughness = 1.0; m.specular = 0.0
        m.emissiveColor = .init(color: .init(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)); m.emissiveIntensity = power; return m
    }

    private func surface(_ c: SIMD3<Float>, rough: Float, metal: Float = 0, normal: TextureResource? = nil) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial(); m.baseColor = .init(tint: .init(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)); m.roughness = .init(floatLiteral: rough); m.metallic = .init(floatLiteral: metal)
        if let normal { m.normal = .init(texture: .init(normal)) }; return m
    }

    @discardableResult private func box(_ size: SIMD3<Float>, _ at: SIMD3<Float>, _ m: any Material, in e: Entity, corner: Float = 0.015, turn: Float = 0) -> ModelEntity {
        let b = ModelEntity(mesh: .generateBox(size: size, cornerRadius: corner), materials: [m]); b.position = at; b.orientation = simd_quatf(angle: turn, axis: [0, 1, 0]); e.addChild(b); return b
    }

    // MARK: the city

    private func addCity(to e: Entity) {
        var pos: [SIMD3<Float>] = [], nor: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], ix: [UInt32] = []
        func block(_ c: SIMD3<Float>, _ s: SIMD3<Float>, _ shift: SIMD2<Float>) {
            let faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [([0, 0, 1], [1, 0, 0], [0, 1, 0]), ([0, 0, -1], [-1, 0, 0], [0, 1, 0]), ([1, 0, 0], [0, 0, -1], [0, 1, 0]), ([-1, 0, 0], [0, 0, 1], [0, 1, 0]), ([0, 1, 0], [1, 0, 0], [0, 0, -1])]
            for (i, (n, r, u)) in faces.enumerated() {
                let k = UInt32(pos.count), w = simd_length(r * s), h = simd_length(u * s)
                for (a, b) in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)] as [(Float, Float)] {
                    pos.append(c + (n * 0.5 + r * a + u * b) * s); nor.append(n)
                    uv.append(i == 4 ? shift : shift + SIMD2((a + 0.5) * w / 48, (b + 0.5) * h / 48))
                }
                ix += [k, k + 1, k + 2, k, k + 2, k + 3]
            }
        }
        for gx in -9...9 { for gz in -4...9 {
            let r = { (s: Int) in Paint.hash(gx, gz, s) }, x = Float(gx) * 24 + (r(1) - 0.5) * 8, z = Float(gz) * 24 + (r(2) - 0.5) * 8 + 8
            if max(abs(x), abs(z)) < 25 { continue }
            let near = simd_length(SIMD2(x, z)), sea = z < -40
            let top = sea ? -34 + r(3) * 14 : -20 + pow(r(3), 2.2) * (near < 60 ? 22 : 74), foot: Float = -46
            let w = 13 + r(4) * 7, d = 13 + r(5) * 7, sh = SIMD2(Float(Int(r(6) * 15)) / 16, Float(Int(r(7) * 15)) / 16)
            block([x, (top + foot) / 2, z], [w, top - foot, d], sh)
            if r(8) > 0.45 { block([x + (r(9) - 0.5) * 5, top + 2, z], [w * 0.5, 4 + r(10) * 7, d * 0.5], sh) }
        } }
        var m = PhysicallyBasedMaterial(); let n = 16
        func pane(_ u: Float, _ v: Float) -> (Float, Float, Int, Int) { let x = u * Float(n), y = v * Float(n), cx = Int(x), cy = Int(y), fx = x - Float(cx), fy = y - Float(cy); let w = smooth(0.13, 0.17, fx) * (1 - smooth(0.83, 0.87, fx)) * smooth(0.24, 0.28, fy) * (1 - smooth(0.80, 0.84, fy)); return (w, fy, cx, cy) }
        m.baseColor = .init(texture: .init(Paint.texture(1024, 1024, .color) { u, v in let (w, _, x, _) = pane(u, v); let wall = mix([0.42, 0.36, 0.40], [0.55, 0.44, 0.42], Paint.hash(x / 4, 1, 5)) * (0.86 + 0.2 * Paint.noise(u * 64, v * 64, period: 64)); return SIMD4(mix(wall, [0.10, 0.11, 0.17], w), 1) }))
        m.roughness = .init(texture: .init(Paint.texture(1024, 1024, .raw) { u, v in let w = pane(u, v).0; return SIMD4(repeating: 0.85 - 0.72 * w) }))
        m.emissiveColor = .init(texture: .init(Paint.texture(1024, 1024, .color) { u, v in
            let (w, fy, x, y) = pane(u, v), on = Paint.hash(x, y, 21); if on < 0.68 { return [0, 0, 0, 1] }
            let warm = mix([1, 0.66, 0.32], on > 0.95 ? [0.55, 0.8, 1] : [1, 0.82, 0.56], Paint.hash(x, y, 4)); return SIMD4(warm * w * (0.4 + 0.6 * Paint.hash(x, y, 9)) * (0.65 + 0.5 * (1 - fy)), 1) }))
        m.emissiveIntensity = 2.6
        var d = MeshDescriptor(); d.positions = .init(pos); d.normals = .init(nor); d.textureCoordinates = .init(uv); d.primitives = .triangles(ix)
        e.addChild(ModelEntity(mesh: try! .generate(from: [d]), materials: [m]))
        var sea = surface([0.05, 0.08, 0.14], rough: 0.30, normal: Paint.normals(512, strength: 7) { u, v in Paint.clouds(u * 12, v * 30, period: 12 * 30, octaves: 4, seed: 31) })
        sea.textureCoordinateTransform = .init(scale: [150, 150])
        let w = ModelEntity(mesh: .generatePlane(width: 7000, depth: 3600), materials: [sea]); w.position = [0, -46, -1910]; e.addChild(w)
        let g = ModelEntity(mesh: .generatePlane(width: 900, depth: 500), materials: [surface([0.10, 0.09, 0.12], rough: 0.9)]); g.position = [0, -46.2, 140]; e.addChild(g)
        let fade = Paint.texture(8, 256, .raw) { _, v in SIMD4(repeating: smooth(0, 1, v) * 0.9) }
        for i in 0..<4 { // evening haze: thin sheets that fade out upwards
            var h = UnlitMaterial(applyPostProcessToneMap: false); h.color = .init(tint: .init(red: 0.86, green: 0.47, blue: 0.44, alpha: 1)); h.blending = .transparent(opacity: .init(scale: 0.17 + Float(i) * 0.05, texture: .init(fade))); h.faceCulling = .none; h.writesDepth = false
            var p: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = []; let r = 46 + Float(i) * 50, n = 48, up: Float = 3 + Float(i) * 13
            for k in 0...n { let a = Float(k) / Float(n) * 2 * .pi; p += [[sin(a) * r, -47, cos(a) * r], [sin(a) * r, up, cos(a) * r]]; t += [[0, 0], [0, 1]]; if k < n { let q = UInt32(k * 2); ix += [q, q + 2, q + 1, q + 1, q + 2, q + 3] } }
            var d = MeshDescriptor(); d.positions = .init(p); d.textureCoordinates = .init(t); d.primitives = .triangles(ix); e.addChild(ModelEntity(mesh: try! .generate(from: [d]), materials: [h]))
        }
    }

    // MARK: the roof

    private func puddle(_ u: Float, _ v: Float) -> Float { smooth(0.50, 0.60, Paint.clouds(u * 5, v * 5, period: 5, octaves: 4, seed: 12)) }

    private func addFloor() {
        let grit = { (u: Float, v: Float) -> Float in let s = min(abs((u * 6).truncatingRemainder(dividingBy: 1) - 0.5), abs((v * 6).truncatingRemainder(dividingBy: 1) - 0.5)); return Paint.clouds(u * 60, v * 60, period: 60, octaves: 3, seed: 5) * 0.5 + smooth(0, 0.012, s) * 0.9 }
        let wet = { (u: Float, v: Float) -> Float in self.puddle(u, v) }
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(texture: .init(Paint.texture(2048, 2048, .color) { u, v in let g = grit(u, v), s = Paint.clouds(u * 9, v * 9, period: 9, seed: 17); return SIMD4(mix([0.17, 0.155, 0.165], [0.33, 0.29, 0.28], s) * (0.42 + 0.5 * g) * (1 - 0.6 * wet(u, v)), 1) }))
        m.roughness = .init(texture: .init(Paint.texture(1024, 1024, .raw) { u, v in SIMD4(repeating: 0.62 + 0.2 * Paint.clouds(u * 30, v * 30, period: 30, seed: 2) - 0.72 * wet(u, v)) }))
        m.normal = .init(texture: .init(Paint.normals(2048, strength: 1.5) { u, v in grit(u, v) * (1 - wet(u, v)) }))
        m.blending = .transparent(opacity: .init(texture: .init(Paint.texture(1024, 1024, .raw) { u, v in SIMD4(repeating: 0.985 - 0.50 * wet(u, v)) })))
        // the floor, the low walls and the stair house stop things; anything knocked over the wall falls to the street
        let h = Rooftop.half, solids: [ShapeResource] = ([([18.4, 0.86, 0.3], [0, 0.43, -h]), ([18.4, 0.86, 0.3], [0, 0.43, h]), ([0.3, 0.86, 18], [-h, 0.43, 0]), ([0.3, 0.86, 18], [h, 0.43, 0]), ([3.2, 2.8, 2.6], [-6.6, 1.4, -5.2])] as [(SIMD3<Float>, SIMD3<Float>)]).map { .generateBox(size: $0.0).offsetBy(translation: $0.1) }
        let f = ModelEntity(mesh: .generatePlane(width: Rooftop.half * 2, depth: Rooftop.half * 2), materials: [m])
        f.components.set(CollisionComponent(shapes: [.generateBox(width: 18.2, height: 1, depth: 18.2).offsetBy(translation: [0, -0.5, 0])] + solids)); f.components.set(PhysicsBodyComponent(massProperties: .default, material: .generate(friction: 0.8, restitution: 0.1), mode: .static)); root.addChild(f)
    }

    private func addDeck(to e: Entity) {
        let h = Rooftop.half, plaster = Paint.normals(512, strength: 1.2) { u, v in Paint.clouds(u * 24, v * 24, period: 24, seed: 41) }
        let wall = surface([0.50, 0.40, 0.38], rough: 0.8, normal: plaster), cap = surface([0.62, 0.55, 0.52], rough: 0.55, normal: plaster), steel = surface([0.55, 0.55, 0.60], rough: 0.32, metal: 0.9), paint = surface([0.62, 0.62, 0.64], rough: 0.45), dark = surface([0.06, 0.06, 0.08], rough: 0.85), wood = surface([0.36, 0.20, 0.12], rough: 0.7, normal: plaster)
        for (s, p) in [([h * 2 + 0.4, 0.8, 0.22], [0, 0.4, -h]), ([h * 2 + 0.4, 0.8, 0.22], [0, 0.4, h]), ([0.22, 0.8, h * 2], [-h, 0.4, 0]), ([0.22, 0.8, h * 2], [h, 0.4, 0])] as [(SIMD3<Float>, SIMD3<Float>)] {
            box(s, p, wall, in: e); box([s.x + (s.x < 1 ? 0.12 : 0), 0.08, s.z + (s.z < 1 ? 0.12 : 0)], p + [0, 0.42, 0], cap, in: e)
        }
        // stair house, with a warm lamp over the door
        box([3.2, 2.7, 2.6], [-6.6, 1.35, -5.2], wall, in: e); box([3.5, 0.14, 2.9], [-6.6, 2.77, -5.2], cap, in: e); box([0.95, 2.05, 0.06], [-5.9, 1.02, -3.88], surface([0.12, 0.26, 0.30], rough: 0.4), in: e); box([0.34, 0.09, 0.14], [-5.9, 2.28, -3.82], glow([1, 0.72, 0.38], 5), in: e)
        // air conditioners
        for (x, z, t) in [(6.9, -6.4, 0.08), (6.9, -4.6, -0.05), (-7.4, 3.8, 1.6)] as [(Float, Float, Float)] {
            let u = Entity(); u.position = [x, 0, z]; u.orientation = simd_quatf(angle: t, axis: [0, 1, 0]); e.addChild(u)
            box([1.35, 1.0, 1.15], [0, 0.66, 0], paint, in: u, corner: 0.04); for sx in [-0.5, 0.5] as [Float] { box([0.1, 0.18, 1.1], [sx, 0.09, 0], dark, in: u) }
            let fan = ModelEntity(mesh: .generateCylinder(height: 0.05, radius: 0.42), materials: [dark]); fan.position = [0, 1.17, 0]; u.addChild(fan)
            for i in 0..<7 { box([1.14, 0.03, 0.02], [0, 0.32 + Float(i) * 0.1, 0.585], dark, in: u, corner: 0) }
        }
        // water tank on legs
        let tank = Entity(); tank.position = [6.4, 0, 5.6]; e.addChild(tank)
        let body = ModelEntity(mesh: .generateCylinder(height: 2.3, radius: 1.25), materials: [wood]); body.position.y = 3.2; tank.addChild(body); let hat = ModelEntity(mesh: .generateCone(height: 0.8, radius: 1.42), materials: [dark]); hat.position.y = 4.75; tank.addChild(hat)
        for y in [2.4, 3.2, 4.0] as [Float] { let hoop = ModelEntity(mesh: .generateCylinder(height: 0.06, radius: 1.275), materials: [steel]); hoop.position.y = y; tank.addChild(hoop) }
        for (x, z) in [(-0.8, -0.8), (0.8, -0.8), (-0.8, 0.8), (0.8, 0.8)] as [(Float, Float)] { box([0.12, 2.1, 0.12], [x, 1.05, z], steel, in: tank) }
        for (z, r) in [(-8.2, 0.07), (-7.9, 0.05)] as [(Float, Float)] { let p = ModelEntity(mesh: .generateCylinder(height: 11, radius: r), materials: [steel]); p.position = [1.8, 0.16, z]; p.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]); e.addChild(p) }
        // two loungers, a crate table and some potted palms
        let cloth = surface([0.70, 0.30, 0.24], rough: 0.85, normal: plaster), leaf = surface([0.07, 0.19, 0.09], rough: 0.5), pot = surface([0.50, 0.24, 0.16], rough: 0.7, normal: plaster)
        for (x, t) in [(-3.6, 0.5), (-5.2, 0.35)] as [(Float, Float)] {
            let l = Entity(); l.position = [x, 0, 2.6]; l.orientation = simd_quatf(angle: t, axis: [0, 1, 0]); e.addChild(l)
            box([0.66, 0.09, 1.25], [0, 0.36, 0.1], cloth, in: l, corner: 0.04); let back = box([0.66, 0.09, 0.75], [0, 0.60, 0.92], cloth, in: l, corner: 0.04); back.orientation = simd_quatf(angle: -0.75, axis: [1, 0, 0])
            for (a, b) in [(-0.28, -0.4), (0.28, -0.4), (-0.28, 0.6), (0.28, 0.6)] as [(Float, Float)] { box([0.05, 0.34, 0.05], [a, 0.17, b], wood, in: l) }
        }
        for (i, at) in ([[-8.1, 0, 0.4], [-3.9, 0, -8.0], [5.2, 0, -8.1], [8.0, 0, -0.9], [2.6, 0, 8.0], [-8.0, 0, 7.6]] as [SIMD3<Float>]).enumerated() {
            let plant = Entity(); plant.position = at; e.addChild(plant); let tub = ModelEntity(mesh: .generateCylinder(height: 0.5, radius: 0.3), materials: [pot]); tub.position.y = 0.25; plant.addChild(tub)
            let tall = 1.1 + Paint.hash(i, 3) * 0.9, trunk = ModelEntity(mesh: .generateCylinder(height: tall, radius: 0.045), materials: [wood]); trunk.position.y = 0.45 + tall / 2; plant.addChild(trunk)
            plant.addChild(ModelEntity(mesh: fronds(seed: i), materials: [{ var m = leaf; m.faceCulling = .none; return m }()])); plant.children[2].position.y = 0.45 + tall
        }
        // string lights between poles
        let poles: [SIMD3<Float>] = [[-8.6, 0, -8.6], [0, 0, -8.7], [8.6, 0, -8.6], [8.7, 0, 0.6]]
        for p in poles { let c = ModelEntity(mesh: .generateCylinder(height: 3.3, radius: 0.035), materials: [dark]); c.position = p + [0, 1.65, 0]; e.addChild(c) }
        let bulb = MeshResource.generateSphere(radius: 0.045), lamp = glow([1, 0.70, 0.36], 7)
        for i in 0..<3 { var last: SIMD3<Float>?; for k in 0...16 {
            let t = Float(k) / 16; var p = poles[i] + (poles[i + 1] - poles[i]) * t; p.y = 3.25 - 0.62 * 4 * t * (1 - t)
            if let a = last { let w = ModelEntity(mesh: .generateBox(size: [0.012, 0.012, simd_length(p - a)]), materials: [dark]); w.look(at: p, from: (p + a) / 2, relativeTo: nil); e.addChild(w) }
            if k % 2 == 1 { let b = ModelEntity(mesh: bulb, materials: [lamp]); b.position = p - [0, 0.07, 0]; e.addChild(b) }; last = p
        } }
    }

    /// A palm crown: arched ribs with a row of thin leaves down each side.
    private func fronds(seed: Int) -> MeshResource {
        var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], ix: [UInt32] = []
        for f in 0..<11 {
            let a = Float(f) / 11 * 2 * .pi + Paint.hash(f, seed) * 0.4, out = SIMD3(sin(a), 0, cos(a)), side = SIMD3(cos(a), 0, -sin(a)), l = 0.95 + Paint.hash(f, seed, 2) * 0.45, lift = 0.35 + Paint.hash(f, seed, 3) * 0.5
            func rib(_ t: Float) -> SIMD3<Float> { out * (l * t) + [0, l * (lift * 1.7 * t - 1.35 * t * t), 0] }
            for k in 1..<22 { let t = Float(k) / 22, b = rib(t), dir = simd_normalize(rib(t + 0.02) - b), len = 0.34 * sin(.pi * min(t * 0.9 + 0.12, 1))
                for s in [-1, 1] as [Float] { let tip = b + (side * s * 0.85 + dir * 0.6 + [0, -0.30, 0]) * len, w = dir * 0.017, i = UInt32(p.count); p += [b - w, b + w, tip]; let q = simd_normalize(simd_cross(tip - b, dir) * s); n += [q, q, q]; ix += [i, i + 1, i + 2] } }
        }
        var d = MeshDescriptor(); d.positions = .init(p); d.normals = .init(n); d.primitives = .triangles(ix); return try! .generate(from: [d])
    }

    private func addNeon(to e: Entity) {
        func sign(_ text: String, _ size: CGFloat, _ colour: SIMD3<Float>, _ at: SIMD3<Float>, _ turn: Float) {
            let font = Tint.systemFontName(size), mesh = MeshResource.generateText(text, extrusionDepth: 0.03, font: font), s = ModelEntity(mesh: mesh, materials: [glow(colour, 4.2)]), c = mesh.bounds.center
            let hold = Entity(); hold.position = at; hold.orientation = simd_quatf(angle: turn, axis: [0, 1, 0]); s.position = [-c.x, -c.y, 0]; hold.addChild(s); e.addChild(hold)
            let l = Entity(); l.components.set(PointLightComponent(color: .init(red: CGFloat(colour.x), green: CGFloat(colour.y), blue: CGFloat(colour.z), alpha: 1), intensity: 26000, attenuationRadius: 9)); l.position = [0, -0.1, 0.7]; hold.addChild(l)
        }
        sign("SQUAD", 0.92, [1, 0.13, 0.42], [-6.6, 3.5, -3.95], 0); sign("open late", 0.42, [0.10, 0.85, 1], [7.4, 2.5, -2.2], -1.35)
        let frame = surface([0.05, 0.05, 0.07], rough: 0.5); for x in [-7.8, -5.4] as [Float] { box([0.06, 1.0, 0.06], [x, 3.3, -4.05], frame, in: e) }; box([3.2, 0.05, 0.05], [-6.6, 3.06, -4.02], frame, in: e)
    }

    // MARK: the target

    private func addTower() {
        let grain = Paint.normals(512, strength: 1.6) { u, v in Paint.noise(u * 6, v * 90, period: 90, seed: 7) * 0.7 + smooth(0, 0.03, abs((v * 5).truncatingRemainder(dividingBy: 1) - 0.5)) * 0.8 }
        let board = Paint.texture(512, 512, .color) { u, v in let g = Paint.noise(u * 5, v * 80, period: 80, seed: 7), gap = smooth(0, 0.025, abs((v * 5).truncatingRemainder(dividingBy: 1) - 0.5)), edge = min(min(u, 1 - u), min(v, 1 - v)), rim = 1 - smooth(0.085, 0.095, edge); return SIMD4(mix([0.40, 0.22, 0.11], [0.68, 0.43, 0.23], g) * (0.3 + 0.7 * max(gap, rim)) * (rim > 0.5 ? 0.82 : 1), 1) }
        var crate = PhysicallyBasedMaterial(); crate.baseColor = .init(texture: .init(board)); crate.normal = .init(texture: .init(grain)); crate.roughness = 0.62
        let plank = surface([0.50, 0.33, 0.20], rough: 0.6, normal: grain), drum = surface([0.75, 0.16, 0.12], rough: 0.34, metal: 0.2), teal = surface([0.06, 0.42, 0.45], rough: 0.36, metal: 0.2)
        func solid(_ m: ModelEntity, _ s: ShapeResource, _ kg: Float, _ at: SIMD3<Float>, _ turn: Float = 0) { m.position = at; m.orientation = simd_quatf(angle: turn, axis: [0, 1, 0]); m.components.set(CollisionComponent(shapes: [s])); m.components.set(PhysicsBodyComponent(shapes: [s], mass: kg, material: .generate(friction: 0.5, restitution: 0.08), mode: .dynamic)); tower.addChild(m) }
        func cube(_ a: Float, _ at: SIMD3<Float>, _ t: Float = 0) { solid(ModelEntity(mesh: .generateBox(size: a, cornerRadius: 0.012), materials: [crate]), .generateBox(size: [a, a, a]), 6, at, t) }
        func barrel(_ m: PhysicallyBasedMaterial, _ at: SIMD3<Float>) { solid(ModelEntity(mesh: .generateCylinder(height: 0.8, radius: 0.27), materials: [m]), .generateBox(size: [0.42, 0.8, 0.42]), 9, at) }
        func beam(_ at: SIMD3<Float>, _ l: Float = 2.5) { solid(ModelEntity(mesh: .generateBox(size: [l, 0.09, 0.7], cornerRadius: 0.01), materials: [plank]), .generateBox(size: [l, 0.09, 0.7]), 5, at) }
        cube(0.8, [-0.95, 0.4, 0], 0.03); cube(0.8, [0.95, 0.4, 0], -0.04); barrel(teal, [0, 0.4, 0]); beam([0, 0.845, 0], 2.7)
        cube(0.7, [-0.75, 1.24, 0], -0.06); cube(0.7, [0.75, 1.24, 0], 0.05); barrel(drum, [0, 1.29, 0]); tower.children[tower.children.count - 1].name = "fuel"; beam([0, 1.735, 0], 2.2)
        cube(0.6, [-0.42, 2.08, 0], 0.09); cube(0.6, [0.42, 2.08, 0], -0.05); beam([0, 2.425, 0], 1.5); cube(0.5, [0, 2.72, 0], 0.4)
        tower.position = [1.6, 0, -5.2]; tower.orientation = simd_quatf(angle: -0.22, axis: [0, 1, 0])
    }
}

extension Entity {
    func visit(_ f: (Entity) -> Void) { f(self); children.forEach { $0.visit(f) } }
}

extension Tint {
    #if os(macOS)
    static func systemFontName(_ s: CGFloat) -> NSFont { NSFont(name: "SnellRoundhand-Black", size: s) ?? .systemFont(ofSize: s, weight: .heavy) }
    #else
    static func systemFontName(_ s: CGFloat) -> UIFont { UIFont(name: "SnellRoundhand-Black", size: s) ?? .systemFont(ofSize: s, weight: .heavy) }
    #endif
}
