import CoreGraphics
import Foundation
import RealityKit
import simd

/// Everything you see in Wick's level, built from the level's numbers. One unit is one block; the whole thing hangs off `root`, so AR can shrink it.
@MainActor
final class Lighthouse {
    let root = Entity()
    private let hero = WickFigure(), shadow = Entity(), lens = Entity(), beams = Entity(), foam: ModelEntity
    private var movers: [Int: Entity] = [:], sparks: [Entity] = [], embers: [Entity] = [], snuffers: [SnufferFigure] = [], lamps: [(flame: Entity, lit: Bool)] = []
    private var bits: [Bit] = [], clock: Float = 0, pressed: Float = 0, bumps: [Int: Float] = [:], lastPlace = SIMD3<Float>.zero, glory: Float = 0
    private let level: Level
    private let weather: Weather, falling: Falling?, king: SnufferFigure?, sunLight = Entity(); private var waves: [Entity] = [], quake: Float = 0
    /// How much the picture should shake, 0 to 1.
    var shake: Float { quake }

    private struct Bit { let e: ModelEntity; var v = SIMD3<Float>.zero, age: Float = 9, life: Float = 1, size: Float = 0.1, pull: Float = 0, grow: Float = 0, spin: Float = 0 }

    private static func soft(_ edge: Float) -> TextureResource { Paint.texture(128, 128, .raw) { u, v in let r = simd_length(SIMD2(u - 0.5, v - 0.5)) * 2; return SIMD4(repeating: 1 - smooth(edge, 1, r)) } }
    private let puffPicture = Lighthouse.soft(0.35), shadePicture = Lighthouse.soft(0.45)

    /// `open` adds the sky and the sea to the horizon. In a real room there is only a pool of water around the island.
    init(_ level: Level, open sky: CGImage?) {
        self.level = level; weather = Weather(level.look); falling = Falling(level.look); king = level.boss ? SnufferFigure(grand: true) : nil
        let foamPicture = Paint.texture(1024, 1024, .raw) { u, v in
            let p = SIMD2(u - 0.5, v - 0.5) * 24, r = simd_length(p) + (Paint.clouds(u * 14, v * 14, period: 14, octaves: 4, seed: 3) - 0.47) * 1.5
            return SIMD4(repeating: max(smooth(9.55, 9.4, r) , max(smooth(0.17, 0.02, abs(r - 9.95)) * 0.65, smooth(0.10, 0.0, abs(r - 10.5)) * 0.35)))
        }
        var froth = Mat.clear([1, 1, 1], 0.85, picture: foamPicture); froth.specular = 0.0; foam = ModelEntity(mesh: Lighthouse.disc(12), materials: [froth])
        let still = Entity(); buildIsland(still); buildTower(still); buildLedges(still); root.addChild(Merge.flatten(still))
        buildWater(open: sky != nil); if let sky { buildSky(sky) }
        buildMovers(); buildTop()

        let gold = Mat.glow([1, 0.66, 0.18], 2.2), ember = Mat.glow([1, 0.24, 0.10], 3.4)
        for p in level.sparks { let e = Entity(); e.position = p; e.add(Shapes.star, gold, scale: SIMD3(repeating: 0.20)); root.addChild(e); sparks.append(e) }
        for p in level.embers { let e = Entity(); e.position = p; e.add(Shapes.star, ember, scale: SIMD3(repeating: 0.40)); e.add(Shapes.ring(0.46, 0.03), Mat.plain([0.9, 0.65, 0.3], 0.25, metal: 1), turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0])); root.addChild(e); embers.append(e) }
        for _ in level.snuffers { let s = SnufferFigure(); root.addChild(s.root); snuffers.append(s) }
        for (i, p) in level.lamps.enumerated() { lamps.append((lampPost(p, facing: atan2(p.x, p.z)), i == 0)) }
        root.addChild(hero.root); if let falling { root.addChild(falling.root) }
        if let king { root.addChild(king.root); for _ in 0..<2 { let w = Entity(); w.add(.generateBox(size: [0.13, 0.34, level.balcony - 1.1], cornerRadius: 0.06), Mat.glow([0.66, 0.30, 1], 5), [0, 0.17, (level.balcony + 1.1) / 2]); w.isEnabled = false; root.addChild(w); waves.append(w) } }
        shadow.add(.generatePlane(width: 0.95, depth: 0.95), { var m = Mat.clear([0, 0, 0], 0.5, picture: shadePicture); m.specular = 0.0; return m }()); root.addChild(shadow)
        for i in 0..<56 { let e = ModelEntity(mesh: i % 2 == 0 ? .generatePlane(width: 2, height: 2) : Shapes.star, materials: [i % 2 == 0 ? Mat.clear([1, 0.98, 0.94], 0.8, picture: puffPicture) : gold]); e.isEnabled = false; root.addChild(e); bits.append(Bit(e: e)) }
        for s in [shadow, foam] + sparks + bits.map(\.e) { s.visit { $0.components.set(DynamicLightShadowComponent(castsShadow: false)) } }
        let c = weather.sunColour, power = sky == nil ? weather.sunPower / 2 : weather.sunPower; sunLight.components.set(DirectionalLightComponent(color: .init(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1), intensity: power)); sunLight.components.set(sky == nil ? DirectionalLightComponent.Shadow(maximumDistance: 5, depthBias: 1) : DirectionalLightComponent.Shadow(maximumDistance: 46, depthBias: 2)); sunLight.look(at: .zero, from: weather.sun * 10, relativeTo: nil); root.addChild(sunLight)
    }

    /// A flat circle with a picture laid straight down on it.
    private static func disc(_ r: Float) -> MeshResource {
        var p: [SIMD3<Float>] = [.zero], ix: [UInt32] = []; for i in 0...72 { let a = Float(i) / 72 * 2 * .pi; p.append([sin(a) * r, 0, cos(a) * r]); if i > 0 { ix += [0, UInt32(i), UInt32(i + 1)] } }
        return Shapes.mesh(p, p.map { _ in [0, 1, 0] }, p.map { SIMD2($0.x, -$0.z) / (2 * r) + 0.5 }, ix)
    }

    // MARK: things that never move

    private lazy var stone = Paint.texture(512, 512, .color) { u, v in
        let row = Int(v * 4), x = u * 3 + (row % 2 == 0 ? 0 : 0.5), fx = x - x.rounded(.down), fy = v * 4 - Float(row), seam = smooth(0, 0.05, min(min(fx, 1 - fx) * 1.3, min(fy, 1 - fy))), id = Paint.hash(Int(x.rounded(.down)) % 3, row, 5)
        return SIMD4(mix([0.66, 0.56, 0.46], [0.88, 0.79, 0.66], id * 0.6 + 0.4 * Paint.clouds(u * 12, v * 12, period: 12, seed: 4)) * (0.55 + 0.45 * seam), 1) }
    private lazy var stoneBumps = Paint.normals(512, strength: 1.6) { u, v in let row = Int((v * 4).rounded(.down)), x = u * 3 + (row % 2 == 0 ? 0 : 0.5), fx = x - x.rounded(.down), fy = v * 4 - Float(row); return smooth(0, 0.07, min(min(fx, 1 - fx) * 1.3, min(fy, 1 - fy))) + Paint.clouds(u * 20, v * 20, period: 20, seed: 6) * 0.3 }
    private lazy var grassPicture = Paint.texture(1024, 1024, .color) { [weather] u, v in
        let a = Paint.clouds(u * 8, v * 8, period: 8, seed: 14), b = Paint.noise(u * 170, v * 170, period: 170, seed: 2); return SIMD4(mix(weather.grass.0, weather.grass.1, a * 0.75 + b * 0.35 - 0.05), 1) }
    private lazy var grassBumps = Paint.normals(1024, strength: 0.9) { u, v in Paint.noise(u * 150, v * 150, period: 150, seed: 2) + Paint.noise(u * 60, v * 60, period: 60, seed: 9) }
    private lazy var plankPicture = Paint.texture(512, 512, .color) { u, v in
        let row = Int(v * 4), gap = smooth(0, 0.05, min(v * 4 - Float(row), 1 - v * 4 + Float(row))), g = Paint.noise(u * 5 + Float(row) * 1.7, v * 90, period: 90, seed: 7); return SIMD4(mix([0.46, 0.26, 0.13], [0.76, 0.50, 0.28], g * 0.7 + 0.3 * Paint.hash(row, 2)) * (0.4 + 0.6 * gap), 1) }
    private lazy var grass = Mat.plain([1, 1, 1], 0.85, picture: grassPicture, normal: grassBumps, tile: 1)
    private lazy var rock = Mat.plain([1, 1, 1], 0.8, picture: stone, normal: stoneBumps)
    private let ice = Mat.plain([0.55, 0.84, 0.98], 0.05)
    private lazy var wood = Mat.plain([1, 1, 1], 0.65, picture: plankPicture)
    private let brass = Mat.plain([0.86, 0.60, 0.26], 0.3, metal: 0.95), coral = Mat.plain([0.90, 0.27, 0.20], 0.45), cream = Mat.plain([0.96, 0.92, 0.84], 0.55), navy = Mat.plain([0.09, 0.16, 0.32], 0.5), iron = Mat.plain([0.10, 0.12, 0.16], 0.45, metal: 0.6)

    private func buildIsland(_ e: Entity) {
        let sand = Mat.plain(weather.sand, 0.95, normal: Paint.normals(512, strength: 0.6) { u, v in Paint.noise(u * 90, v * 90, period: 90, seed: 8) + Paint.clouds(u * 10, v * 10, period: 10, seed: 3) }, tile: 5)
        var lawn = grass; lawn.textureCoordinateTransform = .init(scale: [1, 1]) // the lawn is flat, so lay the picture straight down on it
        var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = []; let rings = 14, seg = 96
        for j in 0...rings { for i in 0...seg { let a = Float(i) / Float(seg) * 2 * .pi, w = 6.75 + 0.28 * sin(a * 5 + 1) + 0.17 * sin(a * 9), k = Float(j) / Float(rings), r = min(k * 1.06, 1) * w, y: Float = k > 0.95 ? -0.09 * (k - 0.95) / 0.05 : 0; let q = SIMD3(sin(a) * (r + (k > 0.95 ? 0.05 : 0)), y, cos(a) * (r + (k > 0.95 ? 0.05 : 0))); p.append(q); n.append(k > 0.95 ? simd_normalize([sin(a), 1, cos(a)]) : [0, 1, 0]); t.append(SIMD2(q.x, q.z) / 4.5)
            if j < rings && i < seg { let b = UInt32(j * (seg + 1) + i), m = UInt32(seg + 1); ix += [b, b + m, b + m + 1, b, b + m + 1, b + 1] } } }
        e.add(Shapes.mesh(p, n, t, ix), lawn)
        e.add(Shapes.lathe([[9.7, -0.95], [8.9, -0.55], [8.2, -0.18], [7.7, -0.055], [6.4, -0.04]], around: 96, repeats: [6, 1]), sand)
        // a path of flat stones from the start to the first step
        for (i, d) in stride(from: -8, through: 46, by: 6).enumerated() { let q = Level.at(Float(d) * level.turn, 5.9 - Float(i) * 0.06, 0.0); e.add(Shapes.lathe([[0.36, 0], [0.38, 0.02], [0.35, 0.035], [0, 0.04]], around: 9), Mat.plain([0.80, 0.74, 0.66], 0.8), q, scale: [1, 1, 0.8], turn: simd_quatf(angle: Float(i) * 1.3, axis: [0, 1, 0])) }
        // trees, bushes, rocks and flowers, kept off the path the level uses
        let leaves = weather.leaves.map { Mat.plain($0, 0.8) }, bark = Mat.plain([0.36, 0.22, 0.13], 0.9), grey = Mat.plain([0.62, 0.60, 0.60], 0.85)
        let lumps = (0..<4).map { Shapes.lump(seed: $0 + 3) }, rocks = (0..<3).map { Shapes.lump(seed: $0 + 30, rough: 0.45, detail: 5, faceted: true) }, trunk = Shapes.lathe([[0.16, 0], [0.10, 0.25], [0.075, 1.1]], around: 10)
        for (i, (d, r, s)) in ([(-32, 6.0, 1.1), (-52, 5.3, 0.85), (112, 6.2, 1.05), (214, 6.1, 1.2), (236, 5.6, 0.9), (292, 6.2, 1.0)] as [(Float, Float, Float)]).enumerated() {
            let foot = Level.at(d * level.turn, r, 0); if level.solids.contains(where: { s in if case .box = s.shape { let p = s.center - foot; return s.center.y < 3.6 && s.kind != .crate && simd_length(SIMD2(p.x, p.z)) < 1.5 }; return false }) { continue }
            let tree = Entity(); tree.position = foot; tree.scale = SIMD3(repeating: s); e.addChild(tree); tree.add(trunk, bark)
            for (k, (o, z)) in ([([0, 1.35, 0], 0.62), ([0.36, 1.12, 0.14], 0.42), ([-0.32, 1.18, -0.16], 0.44), ([0.05, 1.80, 0.02], 0.40)] as [(SIMD3<Float>, Float)]).enumerated() { tree.add(lumps[(k + i) % 4], leaves[(k + i) % 3], o, scale: [z, z * 0.88, z], turn: simd_quatf(angle: Float(i * 7 + k), axis: [0, 1, 0])) }
        }
        for i in 0..<46 { let d = Paint.hash(i, 1, 9) * 360, r = 3.0 + Paint.hash(i, 2, 9) * 3.7, q = Level.at(d * level.turn, r, 0), s = 0.13 + Paint.hash(i, 3, 9) * 0.17
            if (d < 62 || d > 345) && r > 4.6 || (160...200).contains(d) && r > 5.4 || (d < 12 || d > 348) { continue }
            if i % 3 == 0 { e.add(rocks[i % 3], grey, q + [0, s * 0.25, 0], scale: [s, s * 0.7, s * 0.9], turn: simd_quatf(angle: d, axis: [0, 1, 0])) } else { for k in 0..<3 { e.add(lumps[(i + k) % 4], leaves[(i + k) % 3], q + [Float(k - 1) * s * 0.8, s * 0.45, Float(k % 2) * s * 0.6], scale: SIMD3(repeating: s * (1 - Float(k) * 0.15))) } } }
        let petals = [Mat.plain([1, 0.94, 0.90], 0.6), Mat.plain([1, 0.52, 0.42], 0.6), Mat.plain([1, 0.78, 0.25], 0.6)], stem = Mat.plain([0.24, 0.5, 0.18], 0.8), dot = Shapes.ball(1, 5)
        for i in 0..<(level.look == .snow ? 0 : 64) { let q = Level.at(Paint.hash(i, 5, 2) * 360, 2.8 + Paint.hash(i, 6, 2) * 3.8, 0), h = 0.16 + Paint.hash(i, 7) * 0.12; e.add(.generateBox(size: [0.014, h, 0.014]), stem, q + [0, h / 2, 0]); e.add(dot, petals[i % 3], q + [0, h, 0], scale: [0.055, 0.028, 0.055]); e.add(dot, petals[2 - i % 2 * 2], q + [0, h + 0.02, 0], scale: SIMD3(repeating: 0.022)) }
        // a small jetty at the back left
        let jetty = Entity(); jetty.position = Level.at(-68, 8.7, -0.02); jetty.orientation = simd_quatf(angle: -68 * .pi / 180, axis: [0, 1, 0]); e.addChild(jetty)
        for i in 0..<9 { jetty.add(.generateBox(size: [1.15, 0.07, 0.27], cornerRadius: 0.02), wood, [0, 0.05, Float(i) * 0.31 - 1.4], turn: simd_quatf(angle: (Paint.hash(i, 9) - 0.5) * 0.06, axis: [0, 1, 0])) }
        for (x, z) in [(-0.55, -0.4), (0.55, -0.4), (-0.55, 1.05), (0.55, 1.05)] as [(Float, Float)] { jetty.add(Shapes.lathe([[0.07, -0.9], [0.07, 0.32], [0, 0.34]], around: 10), bark, [x, 0, z]) }
    }

    private func buildTower(_ e: Entity) {
        // plaster with two broad coral bands, slightly uneven like something painted by hand
        let tall = level.height, colour = weather.band
        let paint = Paint.texture(1024, 1024, .color) { u, v in let h = (1 - v) * tall + (Paint.noise(u * 24, v * 24, period: 24) - 0.5) * 0.05, q = (h + 2.4).truncatingRemainder(dividingBy: 5.4), band = h < 1 || h > tall - 0.3 ? 0 : smooth(0, 0.03, q) * (1 - smooth(2.4, 2.43, q)), dirt = Paint.clouds(u * 9, v * 5, period: 45, seed: 71); return SIMD4(mix([0.97, 0.94, 0.87], colour, band) * (0.84 + 0.22 * dirt), 1) }
        let rough = Paint.normals(1024, strength: 1.1) { u, v in let row = Int((v * 34).rounded(.down)), x = u * 26 + (row % 2 == 0 ? 0 : 0.5), fx = x - x.rounded(.down), fy = v * 34 - Float(row); return smooth(0, 0.10, min(min(fx, 1 - fx), min(fy, 1 - fy))) * 0.55 + Paint.clouds(u * 40, v * 40, period: 40, octaves: 3) * 0.4 }
        e.add(Shapes.lathe([[2.4, 0], [1.8, tall]], around: 72), Mat.plain([1, 1, 1], 0.7, picture: paint, normal: rough))
        e.add(Shapes.lathe([[2.62, 0], [2.66, 0.06], [2.62, 0.34], [2.5, 0.42], [2.38, 0.42]], around: 60, repeats: [7, 1]), Mat.plain([0.80, 0.74, 0.68], 0.85))
        func onWall(_ d: Float, _ y: Float, _ out: Float = 0, _ make: (Entity) -> Void) { let w = Entity(), r = 2.4 - 0.6 * y / tall; w.position = Level.at(d, r + out, y); w.orientation = simd_quatf(angle: d * .pi / 180, axis: [0, 1, 0]) * simd_quatf(angle: -0.6 / tall, axis: [1, 0, 0]); e.addChild(w); make(w) }
        onWall(0, 0) { w in
            let arch: [SIMD2<Float>] = [[0, -0.09], [0.60, -0.09], [0.62, 0], [0.60, 0.09], [0, 0.09]]
            w.add(.generateBox(size: [1.24, 1.75, 0.22], cornerRadius: 0.03), cream, [0, 0.95, 0]); w.add(Shapes.lathe(arch, around: 32), cream, [0, 1.82, 0], turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]))
            w.add(.generateBox(size: [0.92, 1.72, 0.26], cornerRadius: 0.02), navy, [0, 0.92, 0.02]); w.add(Shapes.lathe(arch.map { [$0.x * 0.745, $0.y * 1.35] }, around: 32), navy, [0, 1.78, 0.02], turn: simd_quatf(angle: .pi / 2, axis: [1, 0, 0]))
            w.add(Shapes.ball(0.055, 8), brass, [0.32, 0.95, 0.18]); for y in [0.45, 1.45] as [Float] { w.add(.generateBox(size: [0.8, 0.07, 0.03], cornerRadius: 0.01), brass, [0, y, 0.155]) }
            w.add(.generateBox(size: [1.6, 0.2, 0.7], cornerRadius: 0.05), rock, [0, 0.1, 0.35])
        }
        let warm = Mat.glow([1, 0.66, 0.30], 1.3)
        for (d, y) in [(-28, 5.9), (60, 4.6), (120, 7.0), (180, 2.2), (205, 9.4), (300, 11.4), (20, 11.6), (250, 6.9), (92, 10.6)] as [(Float, Float)] {
            onWall(d * level.turn, y * tall / 14) { w in w.add(.generateBox(size: [0.72, 1.0, 0.16], cornerRadius: 0.05), cream); w.add(.generateBox(size: [0.50, 0.78, 0.20], cornerRadius: 0.03), warm); w.add(.generateBox(size: [0.05, 0.8, 0.23]), navy); w.add(.generateBox(size: [0.52, 0.05, 0.23]), navy); w.add(.generateBox(size: [0.9, 0.09, 0.32], cornerRadius: 0.03), cream, [0, -0.52, 0.05]) }
        }
    }

    private func buildLedges(_ e: Entity) {
        for (i, s) in level.solids.enumerated() {
            guard case .box(let h) = s.shape, [.step, .garden, .ice].contains(s.kind) else { continue }
            let g = Entity(); g.position = s.center; g.orientation = simd_quatf(angle: s.yaw, axis: [0, 1, 0]); e.addChild(g); let lip: Float = 0.13
            if s.kind == .ice { g.add(.generateBox(size: h * 2, cornerRadius: 0.10), ice); for k in 0..<5 { let x = (Paint.hash(i, k, 3) - 0.5) * 1.7 * h.x, l = 0.18 + Paint.hash(i, k, 4) * 0.34; g.add(Shapes.lathe([[0, -l], [0.05, 0]], around: 7), ice, [x, -h.y + 0.02, h.z * 0.86]) } } // icicles
            else {
            g.add(.generateBox(size: [h.x * 2 - 0.06, h.y * 2 - lip, h.z * 2 - 0.06], cornerRadius: 0.09), rock, [0, -lip / 2, 0]); var top = grass; top.textureCoordinateTransform = .init(scale: [h.x * 0.45, h.z * 0.45]); g.add(.generateBox(size: [h.x * 2 + 0.05, lip * 1.6, h.z * 2 + 0.05], cornerRadius: 0.10), top, [0, h.y - lip * 0.8, 0])
            for k in 0..<Int(h.x * 5) { let x = (Paint.hash(i, k, 3) - 0.5) * 2 * h.x, z = h.z + 0.02, l = 0.07 + Paint.hash(i, k, 4) * 0.12; g.add(Shapes.ball(1, 5), grass, [x, h.y - 0.17, z], scale: [0.08, l, 0.035]) } // grass hanging over the front
            }
            let out = simd_length(SIMD2(s.center.x, s.center.z)); guard out < 6 else { // the far step floats on a lump of rock
                g.add(Shapes.lump(seed: 44, rough: 0.5, detail: 7, faceted: true), Mat.plain([0.60, 0.54, 0.50], 0.9), [0, -0.72, 0], scale: [0.46, 0.55, 0.46]); continue }
            for x in (h.x > 1.2 ? [-h.x * 0.62, h.x * 0.62] : [0]) as [Float] { let from = SIMD3<Float>(x * 0.75, -1.25, -(out - 2.15)), to = SIMD3<Float>(x, -h.y + 0.04, h.z * 0.35), d = to - from; g.add(.generateBox(size: [0.17, 0.17, simd_length(d)], cornerRadius: 0.03), wood, (from + to) / 2, turn: simd_quatf(from: [0, 0, 1], to: simd_normalize(d))); let flat = SIMD3<Float>(x, -h.y - 0.06, -(out - 2.1) / 2); g.add(.generateBox(size: [0.17, 0.15, out - 2.0], cornerRadius: 0.03), wood, flat) }
            if s.kind == .garden { for k in 0..<7 { let x = (Paint.hash(i, k, 8) - 0.5) * 1.7 * h.x, z = -h.z * (0.55 + 0.3 * Paint.hash(i, k, 9)), r = 0.13 + Paint.hash(i, k, 10) * 0.14; g.add(Shapes.lump(seed: k + 3, detail: 8), Mat.plain(weather.leaves[k % 2], 0.8), [x, h.y + r * 0.4, z], scale: SIMD3(repeating: r)) } }
        }
    }

    private func buildWater(open: Bool) {
        let ripples = Paint.normals(512, strength: 2.2) { u, v in Paint.clouds(u * 9, v * 9, period: 9, octaves: 4, seed: 31) }
        let shallow = Paint.texture(512, 512, .color) { [weather] u, v in let r = simd_length(SIMD2(u - 0.5, v - 0.5)) * 30; return SIMD4(mix(weather.shallow.0, weather.shallow.1, smooth(8.6, 14, r)), 1) }
        let fade = Paint.texture(512, 512, .raw) { u, v in let r = simd_length(SIMD2(u - 0.5, v - 0.5)) * 30; return SIMD4(repeating: open ? (1 - smooth(11, 15, r)) * 0.8 : (1 - smooth(10.9, 11.3, r)) * 0.82) }
        var near = Mat.plain([1, 1, 1], 0.5, picture: shallow); near.specular = 0.0; near.blending = .transparent(opacity: .init(texture: .init(fade)))
        let pool = root.add(Lighthouse.disc(15), near, [0, -0.44, 0]); pool.components.set(DynamicLightShadowComponent(castsShadow: false)); foam.position = [0, -0.425, 0]; root.addChild(foam)
        if open { let far = Mat.plain(weather.sea, 0.12, normal: ripples, tile: 700); let sea = root.add(.generatePlane(width: 8000, depth: 8000), far, [0, -0.47, 0]); sea.components.set(DynamicLightShadowComponent(castsShadow: false)) }
    }

    private func buildSky(_ picture: CGImage) {
        var m = UnlitMaterial(applyPostProcessToneMap: false); m.color = .init(texture: .init(try! TextureResource(image: picture, options: .init(semantic: .color)))); m.faceCulling = .none
        let nu = 64, nv = 32; var p: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = []
        for j in 0...nv { for i in 0...nu { let u = Float(i) / Float(nu), v = Float(j) / Float(nv), a = (u - 0.5) * 2 * Float.pi, e = (0.5 - v) * Float.pi; p.append(SIMD3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)) * 4500); t.append([u, 1 - v]); if i < nu && j < nv { let k = UInt32(j * (nu + 1) + i), n = UInt32(nu + 1); ix += [k, k + 1, k + n, k + 1, k + n + 1, k + n] } } }
        root.add(Shapes.mesh(p, p.map { -simd_normalize($0) }, t, ix), m).components.set(DynamicLightShadowComponent(castsShadow: false))
    }

    // MARK: things that move

    private func buildMovers() {
        let cracked = Paint.texture(512, 512, .color) { u, v in let a = abs(Paint.clouds(u * 5, v * 5, period: 5, octaves: 4, seed: 51) - 0.47), b = abs(Paint.clouds(u * 7, v * 7, period: 7, octaves: 4, seed: 57) - 0.47); return SIMD4(mix([0.90, 0.84, 0.74], [0.80, 0.70, 0.60], Paint.noise(u * 30, v * 30, period: 30)) * (0.35 + 0.65 * smooth(0, 0.022, min(a, b))), 1) }
        let crateFace = Paint.texture(256, 256, .color) { u, v in let x = abs(u - 0.5), y = abs(v - 0.5), rim = max(x, y) > 0.40, star = sqrt(x) + sqrt(y) < 0.56; let g = Paint.noise(u * 4, v * 40, period: 40); return SIMD4(star ? [1, 0.80, 0.30] : mix([0.62, 0.36, 0.16], [0.85, 0.56, 0.28], g) * (rim ? 0.72 : 1), 1) }
        let crateGlow = Paint.texture(256, 256, .color) { u, v in let k = 1 - smooth(0.52, 0.58, sqrt(abs(u - 0.5)) + sqrt(abs(v - 0.5))); return SIMD4(SIMD3(1, 0.62, 0.16) * k, 1) }
        for (i, s) in level.solids.enumerated() {
            guard case .box(let h) = s.shape else { continue }; let g = Entity(); g.position = s.center; g.orientation = simd_quatf(angle: s.yaw, axis: [0, 1, 0]); let size = h * 2
            switch s.kind {
            case .lift:
                g.add(.generateBox(size: [size.x - 0.1, size.y - 0.04, size.z - 0.1], cornerRadius: 0.05), wood); for z in [-1, 1] as [Float] { g.add(.generateBox(size: [size.x, size.y * 0.72, 0.09], cornerRadius: 0.035), brass, [0, 0, z * (h.z - 0.04)]); g.add(.generateBox(size: [0.09, size.y * 0.72, size.z], cornerRadius: 0.035), brass, [z * (h.x - 0.04), 0, 0]); for x in [-1, 1] as [Float] { g.add(Shapes.ball(0.085, 8), Mat.glow([0.30, 0.90, 1], 2.2), [x * (h.x - 0.06), -0.02, z * (h.z - 0.06)]) } }
                g.add(Shapes.lathe([[0, -0.42], [0.16, -0.36], [0.34, -0.12], [0.36, 0]], around: 20), iron, [0, -h.y + 0.02, 0]); g.add(Shapes.ball(0.12, 8), Mat.glow([0.30, 0.90, 1], 3), [0, -h.y - 0.40, 0])
            case .crumble: g.add(.generateBox(size: size, cornerRadius: 0.07), Mat.plain([1, 1, 1], 0.85, picture: cracked)); for k in 0..<4 { g.add(Shapes.lump(seed: k + 40, rough: 0.5, detail: 5, faceted: true), Mat.plain([0.78, 0.70, 0.62], 0.9), [(Paint.hash(k, i) - 0.5) * size.x * 0.7, -h.y - 0.03, (Paint.hash(k, i, 2) - 0.5) * size.z * 0.7], scale: SIMD3(repeating: 0.2)) }
            case .spring:
                g.add(Shapes.lathe([[0.60, -h.y], [0.66, -h.y + 0.05], [0.60, -h.y + 0.14], [0, -h.y + 0.14]]), brass); for y in [-0.06, 0.05, 0.15] as [Float] { g.add(Shapes.ring(0.44, 0.07), navy, [0, y, 0]) }
                g.add(Shapes.lathe([[0, 0.14], [0.56, 0.14], [0.62, 0.19], [0.56, 0.25], [0, 0.25]]), coral); g.add(Shapes.lathe([[0.30, 0.252], [0.28, 0.262], [0, 0.262]]), cream); let out: Float = 4.7; g.add(.generateBox(size: [0.2, 0.16, out - 2], cornerRadius: 0.03), wood, [0, -h.y - 0.08, -(out - 2.1) / 2])
            case .crate: var m = Mat.plain([1, 1, 1], 0.6, picture: crateFace); m.emissiveColor = .init(texture: .init(crateGlow)); m.emissiveIntensity = 1.6; fresh = m; g.add(.generateBox(size: size, cornerRadius: 0.05), m)
            default: continue
            }
            root.addChild(g); movers[i] = g
        }
    }

    private func buildTop() {
        let top = Entity(); root.addChild(top); let y = level.goal.y, b = level.balcony, last = level.solids[(level.solids.firstIndex { $0.kind == .deck } ?? 1) - 1].center, door = atan2(last.x, last.z) * 180 / .pi // the railing has a gap where the climb arrives
        func shut(_ d: Int) -> Bool { abs(Climb.between(Float(d) * .pi / 180, door * .pi / 180)) > 1.3 / b }
        let still = Entity(); still.add(Shapes.lathe([[1.8, y - 1.4], [2.05, y - 1.0], [b - 0.3, y - 0.65], [b + 0.05, y - 0.5], [b + 0.1, y - 0.42], [b + 0.1, y - 0.02], [b + 0.04, y], [0, y]], around: 64), cream); still.add(Shapes.ring(b + 0.08, 0.07, around: 64), coral, [0, y - 0.26, 0])
        for d in stride(from: 0, to: 360, by: 15) where shut(d) { let a = Level.at(Float(d), level.balcony - 0.05, y), b = Level.at(Float(d + 15), level.balcony - 0.05, y); still.add(Shapes.lathe([[0.04, 0], [0.032, 0.72], [0.06, 0.76], [0, 0.82]], around: 8), iron, a); if shut(d + 15) { for h in [0.38, 0.72] as [Float] { still.add(.generateBox(size: [0.035, 0.035, simd_length(b - a)]), iron, (a + b) / 2 + [0, h, 0], turn: simd_quatf(from: [0, 0, 1], to: simd_normalize(b - a))) } } }
        still.add(Shapes.lathe([[1.08, y], [1.12, y + 0.05], [1.08, y + 0.35], [1, y + 0.4], [0, y + 0.4]], around: 40), navy); for d in stride(from: 0, to: 360, by: 45) { still.add(.generateBox(size: [0.07, 1.75, 0.07]), iron, Level.at(Float(d), 0.98, y + 1.25)) }
        still.add(Shapes.lathe([[1.0, y + 2.08], [1.32, y + 2.08], [1.36, y + 2.16], [1.15, y + 2.5], [0.7, y + 2.95], [0.22, y + 3.2], [0.16, y + 3.4], [0, y + 3.4]], around: 40), coral); still.add(Shapes.ball(0.17, 10), brass, [0, y + 3.52, 0]); still.add(Shapes.lathe([[0.03, 0], [0.012, 0.8]], around: 8), brass, [0, y + 3.6, 0])
        top.addChild(Merge.flatten(still))
        var pane = Mat.plain([0.75, 0.92, 1], 0.05); pane.blending = .transparent(opacity: 0.22); top.add(Shapes.lathe([[0.96, y + 0.4], [0.96, y + 2.1]], around: 32), pane).components.set(DynamicLightShadowComponent(castsShadow: false))
        lens.position = [0, y + 1.22, 0]; for k in -2...2 { lens.add(Shapes.ring(0.42 - abs(Float(k)) * 0.07, 0.085, around: 28), Mat.plain([0.70, 0.78, 0.82], 0.08, metal: 0.4), [0, Float(k) * 0.19, 0]) }; top.addChild(lens)
        let fade = Paint.texture(256, 64, .raw) { u, v in SIMD4(repeating: pow(1 - u, 1.5) * pow(sin(v * .pi), 1.4) * smooth(0.02, 0.05, u) * smooth(0.97, 0.80, u) * smooth(0.02, 0.10, v) * smooth(0.98, 0.90, v)) }
        for s in [0, Float.pi] { let arm = Entity(); arm.orientation = simd_quatf(angle: s, axis: [0, 1, 0]); for tilt in [0, Float.pi / 2] { var p: [SIMD3<Float>] = []; for (x, w) in [(0.3, 0.35), (17, 2.4)] as [(Float, Float)] { p += [[x, -w, 0], [x, w, 0]] }; let q = simd_quatf(angle: tilt, axis: [1, 0, 0]); arm.add(Shapes.mesh(p.map { simd_act(q, $0) }, p.map { _ in [0, 1, 0] }, [[0, 0], [0, 1], [1, 0], [1, 1]], [0, 2, 3, 0, 3, 1]), Mat.clear([1, 0.80, 0.45], 0.75, power: 7, picture: fade)) }; beams.addChild(arm) }
        beams.position = lens.position; beams.isEnabled = false; beams.visit { $0.components.set(DynamicLightShadowComponent(castsShadow: false)) }; top.addChild(beams)
    }

    private func lampPost(_ p: SIMD3<Float>, facing: Float) -> Entity {
        let g = Entity(); g.position = p + simd_act(simd_quatf(angle: facing, axis: [0, 1, 0]), [-0.62, 0, -0.45]); let post = Entity()
        post.add(Shapes.lathe([[0.17, 0], [0.18, 0.05], [0.07, 0.14], [0.045, 0.3], [0.04, 1.2], [0.10, 1.26], [0.12, 1.30], [0, 1.30]], around: 14), iron); post.add(Shapes.lathe([[0.17, 1.64], [0.19, 1.67], [0.10, 1.80], [0.02, 1.86], [0, 1.9]], around: 14), iron); g.addChild(Merge.flatten(post))
        var pane = Mat.plain([1, 0.95, 0.85], 0.1); pane.blending = .transparent(opacity: 0.25); g.add(Shapes.lathe([[0.10, 1.30], [0.16, 1.64]], around: 14), pane)
        let f = Entity(); f.position.y = 1.32; f.add(Shapes.lathe([[0, 0], [0.055, 0.03], [0.07, 0.09], [0.04, 0.18], [0, 0.28]], around: 12), Mat.glow([1, 0.55, 0.16], 7)); g.addChild(f); root.addChild(g); return f
    }

    // MARK: each frame

    private func throwBits(_ n: Int, at p: SIMD3<Float>, stars: Bool, speed: Float, size: Float, life: Float) {
        var left = n; for i in bits.indices where left > 0 && bits[i].age >= bits[i].life && (i % 2 == 1) == stars {
            let a = Float.random(in: 0..<2 * .pi), up = Float.random(in: 0.2...1); left -= 1
            bits[i].v = SIMD3(sin(a), stars ? up * 1.6 : up * 0.35, cos(a)) * speed * Float.random(in: 0.6...1); bits[i].age = 0; bits[i].life = life * Float.random(in: 0.7...1.1); bits[i].size = size * Float.random(in: 0.7...1.2); bits[i].pull = stars ? 9 : -0.4; bits[i].grow = stars ? -1 : 1.4; bits[i].spin = Float.random(in: -3...3); bits[i].e.position = p; bits[i].e.isEnabled = true
        }
    }

    func update(_ c: Climb, _ dt: Float, events: [Climb.Event], view: simd_quatf) {
        clock += dt; let feet = c.place + [0, 0.08, 0]
        for e in events { switch e {
            case .jump: hero.bounce(3.4); throwBits(4, at: feet, stars: false, speed: 1.1, size: 0.11, life: 0.4)
            case .puff: hero.flip(); throwBits(7, at: feet, stars: false, speed: 1.7, size: 0.13, life: 0.45)
            case .land: hero.bounce(-4.6); throwBits(6, at: feet, stars: false, speed: 1.8, size: 0.13, life: 0.45)
            case .spring: hero.bounce(6); pressed = 1; throwBits(5, at: feet, stars: false, speed: 1.6, size: 0.12, life: 0.4)
            case .spark(let i): sparks[i].isEnabled = false; throwBits(4, at: level.sparks[i], stars: true, speed: 2.1, size: 0.07, life: 0.45)
            case .ember(let i): embers[i].isEnabled = false; throwBits(16, at: level.embers[i], stars: true, speed: 3.6, size: 0.12, life: 0.8)
            case .bump(let i): bumps[i] = 0; throwBits(10, at: level.solids[i].center + [0, 0.5, 0], stars: true, speed: 3, size: 0.10, life: 0.7); (movers[i]?.children.first as? ModelEntity)?.model?.materials = [Mat.plain([0.45, 0.32, 0.24], 0.8)]
            case .stomp(let i): hero.bounce(3); throwBits(9, at: c.snuffers[i].place + [0, 0.3, 0], stars: false, speed: 2.4, size: 0.17, life: 0.5); throwBits(5, at: c.snuffers[i].place + [0, 0.4, 0], stars: true, speed: 2.6, size: 0.08, life: 0.5)
            case .hurt: hero.bounce(-5); throwBits(8, at: feet + [0, 0.5, 0], stars: false, speed: 2.2, size: 0.13, life: 0.5)
            case .splash, .carried: throwBits(12, at: feet, stars: false, speed: 2, size: 0.17, life: 0.6)
            case .lamp(let i): lamps[i].lit = true; throwBits(12, at: level.lamps[i] + [0, 1.4, 0], stars: true, speed: 2.4, size: 0.09, life: 0.8)
            case .won: throwBits(26, at: c.place + [0, 1.2, 0], stars: true, speed: 4.4, size: 0.14, life: 1.5)
            case .slam: quake = 0.6; king?.slam(); throwBits(10, at: c.bossPlace + [0, 0.1, 0], stars: false, speed: 3, size: 0.2, life: 0.6)
            case .bossHit: hero.bounce(5); quake = 0.8; king?.hit(); throwBits(16, at: c.bossPlace + [0, 1.5, 0], stars: true, speed: 4, size: 0.12, life: 0.9)
            case .bossDown: hero.bounce(6); quake = 1; king?.hit(); throwBits(28, at: c.bossPlace + [0, 1.0, 0], stars: true, speed: 6, size: 0.2, life: 1.6); throwBits(20, at: c.bossPlace, stars: false, speed: 4, size: 0.3, life: 0.9)
            case .heart, .crumble: break
        } }
        hero.update(c, dt, moved: simd_distance(lastPlace, c.place) > 1.5); lastPlace = c.place
        if let y = c.floor(below: c.place) { let up = c.place.y - y; shadow.isEnabled = true; shadow.position = [c.place.x, y + 0.025, c.place.z]; shadow.scale = SIMD3(repeating: max(1 - up * 0.13, 0.45)) } else { shadow.isEnabled = false }
        for (i, e) in movers {
            let s = level.solids[i]; var p = s.position(at: c.time)
            switch s.kind {
            case .crumble: let w = c.worn[i]; if w >= 0 && w < 0.55 { p += [sin(clock * 70) * 0.03, 0, cos(clock * 63) * 0.03] } else if w >= 0.55 { let f = w - 0.55; p.y -= 14 * f * f }; e.isEnabled = w < 1.3; e.scale = .one
            case .spring: pressed = max(pressed - dt * 3.2, 0); e.scale.y = 1 + sin(pressed * 9) * pressed * 0.45
            case .crate: if let b = bumps[i] { bumps[i] = b + dt; p.y += max(sin(min(b * 11, .pi)), 0) * 0.28 }
            default: break
            }
            e.position = p
        }
        for (i, e) in sparks.enumerated() where e.isEnabled { let a = clock * 2.6 + level.sparks[i].x + level.sparks[i].y; e.orientation = simd_quatf(angle: a, axis: [0, 1, 0]); e.position.y = level.sparks[i].y + sin(a * 0.9) * 0.05 }
        for (i, e) in embers.enumerated() where e.isEnabled { e.orientation = simd_quatf(angle: clock * 1.5, axis: [0, 1, 0]); e.position.y = level.embers[i].y + sin(clock * 1.8 + Float(i)) * 0.09 }
        for (i, f) in snuffers.enumerated() { let s = c.snuffers[i], path = level.snuffers[i]; f.update(s, heading: s.towardB ? path.b - path.a : path.a - path.b, dt) }
        quake = max(quake - dt * 1.8, 0); falling?.update(around: c.place, dt)
        if let b = c.boss { king?.update(b, at: c.bossPlace, facing: c.place - c.bossPlace, dt); for (i, w) in waves.enumerated() { w.isEnabled = b.wave != nil; w.position.y = c.level.goal.y; w.orientation = simd_quatf(angle: b.waveFrom + (b.wave ?? 0) * (i == 0 ? 1 : -1), axis: [0, 1, 0]) } }
        if level.look == .storm, !c.won { let t = clock.truncatingRemainder(dividingBy: 9.3), f: Float = (t > 6 && t < 6.07) || (t > 6.16 && t < 6.30) ? 3.2 : 1; sunLight.components[DirectionalLightComponent.self]?.intensity = weather.sunPower * f } // lightning
        for l in lamps { let f = 1 + 0.12 * sin(clock * 15) + 0.05 * sin(clock * 26); l.flame.isEnabled = l.lit; l.flame.scale = [1, f, 1] }
        for i in bits.indices where bits[i].e.isEnabled {
            bits[i].age += dt; let k = bits[i].age / bits[i].life; if k >= 1 { bits[i].e.isEnabled = false; continue }
            bits[i].v.y -= bits[i].pull * dt; bits[i].v *= bits[i].pull > 0 ? 1 : max(1 - dt * 5, 0); bits[i].e.position += bits[i].v * dt; bits[i].e.scale = SIMD3(repeating: bits[i].size * (bits[i].grow > 0 ? (0.6 + bits[i].grow * k) * (1 - k * k * k) : 1 - k * k)); bits[i].e.setOrientation(view * simd_quatf(angle: bits[i].spin * bits[i].age, axis: [0, 0, 1]), relativeTo: nil)
            if bits[i].grow > 0 { bits[i].e.components.set(OpacityComponent(opacity: 1 - k)) }
        }
        let swell = 1 + sin(clock * 0.9) * 0.012; foam.scale = [swell, 1, swell]
        if c.won && level.boss && glory > 1 && Int(glory * 1.8) != Int((glory + dt) * 1.8) { let a = Float.random(in: 0..<2 * .pi); throwBits(16, at: [sin(a) * 6, level.height + Float.random(in: 0...5), cos(a) * 6], stars: true, speed: 6, size: 0.55, life: 1.7) } // fireworks for the last lamp
        if c.won { if glory == 0 { for l in lens.children { (l as? ModelEntity)?.model?.materials = [Mat.glow([1, 0.80, 0.42], 7)] }; beams.isEnabled = true }; glory = min(glory + dt, 60); beams.scale = SIMD3(repeating: 1) * [min(glory * 0.8, 1), 1, min(glory * 0.8, 1)]; beams.orientation = simd_quatf(angle: glory * 0.8, axis: [0, 1, 0]) }
        lens.orientation = simd_quatf(angle: clock * 0.4, axis: [0, 1, 0])
    }

    func reset() {
        (sparks + embers).forEach { $0.isEnabled = true }; for i in lamps.indices { lamps[i].lit = i == 0 }; glory = 0; beams.isEnabled = false; bumps = [:]
        for l in lens.children { (l as? ModelEntity)?.model?.materials = [Mat.plain([0.70, 0.78, 0.82], 0.08, metal: 0.4)] }
        for (i, e) in movers where level.solids[i].kind == .crate { if let m = fresh { (e.children.first as? ModelEntity)?.model?.materials = [m] } }
    }
    /// What an unopened crate looks like, remembered so a new climb can put it back.
    private var fresh: (any Material)?
}
