import CoreGraphics
import RealityKit
import simd

/// The colours and light of one climb: a clear day, a sunset, snow or a storm.
struct Weather {
    var low: SIMD3<Float> = [0.93, 0.93, 0.88], mid: SIMD3<Float> = [0.50, 0.76, 0.93], high: SIMD3<Float> = [0.10, 0.36, 0.74]      // sky, from the horizon up
    var under: (SIMD3<Float>, SIMD3<Float>) = ([0.62, 0.80, 0.86], [0.05, 0.30, 0.42]), cloud: (SIMD3<Float>, SIMD3<Float>) = ([0.72, 0.78, 0.88], [1, 0.98, 0.94]), cover: Float = 0
    var sun = simd_normalize(SIMD3<Float>(0.55, 0.62, 0.72)), sunColour: SIMD3<Float> = [1, 0.90, 0.74], sunPower: Float = 5200, sunGlow: SIMD3<Float> = [1, 0.86, 0.6]
    var sea: SIMD3<Float> = [0.03, 0.30, 0.42], shallow: (SIMD3<Float>, SIMD3<Float>) = ([0.36, 0.86, 0.80], [0.04, 0.42, 0.56])
    var grass: (SIMD3<Float>, SIMD3<Float>) = ([0.20, 0.46, 0.13], [0.50, 0.72, 0.22]), sand: SIMD3<Float> = [0.93, 0.80, 0.58], band: SIMD3<Float> = [0.90, 0.29, 0.21]
    var leaves: [SIMD3<Float>] = [[0.18, 0.44, 0.20], [0.30, 0.56, 0.20], [0.52, 0.66, 0.22]]
    var exposure: Float = 1.15, ending: Float = 0.36     // brightness while climbing, and once the lamp is lit

    init(_ look: Level.Look) {
        switch look {
        case .day: break
        case .sunset:
            low = [1.0, 0.64, 0.36]; mid = [0.90, 0.46, 0.50]; high = [0.27, 0.20, 0.50]; under = ([0.86, 0.50, 0.42], [0.16, 0.12, 0.32]); cloud = ([0.58, 0.32, 0.50], [1, 0.74, 0.50])
            sun = simd_normalize([0.80, 0.30, 0.62]); sunColour = [1, 0.66, 0.38]; sunPower = 6000; sunGlow = [1, 0.62, 0.30]; sea = [0.14, 0.13, 0.32]; shallow = ([0.62, 0.62, 0.60], [0.18, 0.22, 0.46])
            grass = ([0.32, 0.38, 0.10], [0.70, 0.62, 0.20]); band = [0.08, 0.40, 0.46]; leaves = [[0.72, 0.30, 0.10], [0.82, 0.48, 0.12], [0.60, 0.20, 0.14]]; ending = 0.40
        case .snow:
            low = [0.94, 0.95, 0.97]; mid = [0.66, 0.80, 0.93]; high = [0.24, 0.45, 0.76]; under = ([0.72, 0.82, 0.90], [0.08, 0.26, 0.40]); sun = simd_normalize([-0.62, 0.52, 0.70]); sunColour = [1, 0.95, 0.90]; sunPower = 4300
            sea = [0.05, 0.24, 0.38]; shallow = ([0.62, 0.86, 0.92], [0.08, 0.36, 0.54]); grass = ([0.76, 0.84, 0.94], [0.96, 0.98, 1.0]); sand = [0.84, 0.89, 0.95]; band = [0.13, 0.34, 0.66]
            leaves = [[0.15, 0.34, 0.30], [0.32, 0.50, 0.48], [0.86, 0.92, 0.97]]; exposure = 0.98; ending = 0.33
        case .storm:
            low = [0.50, 0.45, 0.54]; mid = [0.24, 0.25, 0.37]; high = [0.06, 0.07, 0.15]; under = ([0.28, 0.28, 0.38], [0.03, 0.06, 0.12]); cloud = ([0.09, 0.09, 0.16], [0.38, 0.36, 0.46]); cover = 0.10
            sun = simd_normalize([0.45, 0.72, 0.62]); sunColour = [0.72, 0.80, 1]; sunPower = 3600; sunGlow = [0.3, 0.3, 0.42]; sea = [0.02, 0.09, 0.16]; shallow = ([0.20, 0.46, 0.52], [0.03, 0.16, 0.26])
            grass = ([0.10, 0.26, 0.17], [0.28, 0.44, 0.27]); sand = [0.56, 0.52, 0.50]; band = [0.40, 0.16, 0.44]; leaves = [[0.10, 0.24, 0.20], [0.16, 0.32, 0.24], [0.26, 0.38, 0.28]]; exposure = 1.5; ending = 1.1
        }
    }

    func sky(_ d: SIMD3<Float>) -> SIMD3<Float> {
        let up = d.y; if up < 0 { return mix(under.0, under.1, smooth(0, 0.35, -up)) }
        var c = mix(mix(low, mid, smooth(0, 0.22, up)), high, smooth(0.12, 0.85, up))
        let a = atan2(d.x, d.z) * 16 / .pi + 16, puffs = Paint.clouds(a, up * 15 + 3, period: 32, octaves: 5, seed: 23) + cover, k = smooth(0.50, 0.60, puffs + 0.10 * (1 - smooth(0.0, 0.5, up)) - 0.05) * smooth(0.015, 0.06, up) * (1 - smooth(0.35, 0.75, up) * (cover > 0 ? 0.3 : 1))
        let light = Paint.clouds(a + 0.25, up * 15 + 3.5, period: 32, octaves: 4, seed: 23) + cover
        c = mix(c, mix(cloud.0, cloud.1, smooth(-0.10, 0.12, puffs - light + 0.03)), k * 0.94)
        let s = max(simd_dot(d, sun), 0); return simd_min(c + sunGlow * (pow(s, 24) * 0.25 + pow(s, 700) * 2), .one)
    }
    @MainActor func picture() -> CGImage { Paint.image(2048, 1024) { u, v in let a = (u - 0.5) * 2 * Float.pi, e = (0.5 - v) * Float.pi; return SIMD4(sky([sin(a) * cos(e), sin(e), -cos(a) * cos(e)]), 1) } }
}

/// Snow or rain falling around whoever is climbing.
@MainActor
final class Falling {
    let root = Entity()
    private var bits: [ModelEntity] = [], clock: Float = 0
    private let snow: Bool
    init?(_ look: Level.Look) {
        guard look == .snow || look == .storm else { return nil }; snow = look == .snow
        let mesh: MeshResource = snow ? Shapes.ball(0.035, 4) : .generateBox(size: [0.012, 0.55, 0.012]); let m = snow ? Mat.glow([0.95, 0.98, 1], 0.9) : Mat.clear([0.70, 0.80, 0.95], 0.35, power: 0.8)
        for _ in 0..<80 { let e = ModelEntity(mesh: mesh, materials: [m]); e.components.set(DynamicLightShadowComponent(castsShadow: false)); root.addChild(e); bits.append(e) }
    }
    func update(around p: SIMD3<Float>, _ dt: Float) {
        clock += dt; let tall: Float = 11, speed: Float = snow ? 1.1 : 17
        for (i, e) in bits.enumerated() {
            let a = Paint.hash(i, 1, 90) * 2 * .pi, r = 2.6 + sqrt(Paint.hash(i, 2, 90)) * 7, fall = (Paint.hash(i, 3, 90) * tall + clock * speed * (0.8 + 0.4 * Paint.hash(i, 4, 90)) + p.y).truncatingRemainder(dividingBy: tall), y = p.y + 7 - fall
            e.isEnabled = y > -0.3; e.position = [sin(a) * r + (snow ? sin(clock * 0.8 + Float(i)) * 0.4 : fall * 0.10), y, cos(a) * r]; if !snow { e.orientation = simd_quatf(angle: 0.10, axis: [0, 0, 1]) }
        }
    }
}
