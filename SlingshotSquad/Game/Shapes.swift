import Foundation
import RealityKit
import simd

/// Meshes made by spinning an outline or by roughening a ball. Outlines run from the bottom, up the outside, to the top.
@MainActor
enum Shapes {
    static func lathe(_ outline: [SIMD2<Float>], around: Int = 40, repeats: SIMD2<Float> = [1, 1]) -> MeshResource {
        var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = []
        let steps = zip(outline, outline.dropFirst()).map { $1 - $0 }, lengths = steps.map { simd_length($0) }, total = max(lengths.reduce(0, +), 1e-5)
        let flat = steps.map { simd_length($0) > 1e-6 ? simd_normalize(SIMD2($0.y, -$0.x)) : SIMD2<Float>(1, 0) }; var run: Float = 0
        for i in steps.indices {
            let before = i > 0 && simd_dot(flat[i - 1], flat[i]) > 0.55 ? simd_normalize(flat[i - 1] + flat[i]) : flat[i], after = i + 1 < flat.count && simd_dot(flat[i + 1], flat[i]) > 0.55 ? simd_normalize(flat[i + 1] + flat[i]) : flat[i]
            let base = UInt32(p.count), v0 = run / total, v1 = (run + lengths[i]) / total; run += lengths[i]
            for k in 0...around { let a = Float(k) / Float(around) * 2 * .pi, s = sin(a), c = cos(a), u = Float(k) / Float(around) * repeats.x
                p += [[s * outline[i].x, outline[i].y, c * outline[i].x], [s * outline[i + 1].x, outline[i + 1].y, c * outline[i + 1].x]]; n += [[s * before.x, before.y, c * before.x], [s * after.x, after.y, c * after.x]]; t += [[u, v0 * repeats.y], [u, v1 * repeats.y]]
                if k < around { let q = base + UInt32(k * 2); ix += [q, q + 2, q + 3, q, q + 3, q + 1] } }
        }
        return mesh(p, n, t, ix)
    }

    static func ball(_ r: Float = 1, _ detail: Int = 14) -> MeshResource { lathe((0...detail).map { let a = Float($0) / Float(detail) * .pi; return [sin(a) * r, -cos(a) * r] }, around: detail * 2) }
    static func ring(_ big: Float, _ thin: Float, around: Int = 32) -> MeshResource { lathe((0...12).map { let a = Float($0) / 12 * 2 * .pi - .pi; return [big + cos(a) * thin, sin(a) * thin] }, around: around) }

    /// A lumpy ball: leaves, rocks, clouds of foliage.
    static func lump(seed: Int, rough: Float = 0.28, detail: Int = 12, faceted: Bool = false) -> MeshResource {
        func at(_ i: Int, _ j: Int) -> SIMD3<Float> { let a = Float(i % (detail * 2)) / Float(detail * 2) * 2 * .pi, e = Float(j) / Float(detail) * .pi, d = SIMD3(sin(a) * sin(e), -cos(e), cos(a) * sin(e)); return d * (1 + rough * (Paint.noise(d.x * 1.8 + d.z * 0.7 + 9, d.y * 1.8 + d.z * 1.5 + 9, period: 64, seed: seed) - 0.5) * 2) }
        var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = []
        for j in 0..<detail { for i in 0..<detail * 2 {
            let q = [at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)], face = simd_cross(q[2] - q[0], q[3] - q[1]), k = UInt32(p.count); if simd_length(face) < 1e-7 { continue }
            p += q; n += faceted ? Array(repeating: simd_normalize(face), count: 4) : q.map { simd_normalize($0 + simd_normalize(face) * 0.7) }; t += [[0, 0], [1, 0], [1, 1], [0, 1]]; ix += [k, k + 1, k + 2, k, k + 2, k + 3]
        } }
        return mesh(p, n, t, ix)
    }

    /// A four-pointed twinkle.
    static let star: MeshResource = {
        var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], ix: [UInt32] = []
        let edge = (0..<8).map { i -> SIMD3<Float> in let a = Float(i) / 8 * 2 * .pi, r: Float = i % 2 == 0 ? 1 : 0.42; return [sin(a) * r, cos(a) * r, 0] }
        for i in 0..<8 { for s in [1, -1] as [Float] { let a = edge[i], b = edge[(i + 1) % 8], c = SIMD3<Float>(0, 0, 0.34 * s), q = s > 0 ? [c, b, a] : [c, a, b], k = UInt32(p.count), f = simd_normalize(simd_cross(q[1] - q[0], q[2] - q[0])); p += q; n += [f, f, f]; ix += [k, k + 1, k + 2] } }
        return mesh(p, n, p.map { SIMD2($0.x, $0.y) * 0.5 + 0.5 }, ix)
    }()

    static func mesh(_ p: [SIMD3<Float>], _ n: [SIMD3<Float>], _ t: [SIMD2<Float>], _ ix: [UInt32]) -> MeshResource {
        var d = MeshDescriptor(); d.positions = .init(p); d.normals = .init(n); d.textureCoordinates = .init(t); d.primitives = .triangles(ix); return try! .generate(from: [d])
    }
}

@MainActor
enum Mat {
    static func plain(_ c: SIMD3<Float>, _ rough: Float = 0.6, metal: Float = 0, picture: TextureResource? = nil, normal: TextureResource? = nil, tile: Float = 1) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial(); let tint = Tint(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
        m.baseColor = picture.map { .init(tint: tint, texture: .init($0)) } ?? .init(tint: tint); m.roughness = .init(floatLiteral: rough); m.metallic = .init(floatLiteral: metal); if let normal { m.normal = .init(texture: .init(normal)) }
        m.textureCoordinateTransform = .init(scale: [tile, tile]); return m
    }
    static func glow(_ c: SIMD3<Float>, _ power: Float) -> PhysicallyBasedMaterial { var m = plain(c * 0.15, 1); m.emissiveColor = .init(color: .init(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)); m.emissiveIntensity = power; return m }
    static func clear(_ c: SIMD3<Float>, _ opacity: Float, power: Float = 0, picture: TextureResource? = nil) -> PhysicallyBasedMaterial {
        var m = power > 0 ? glow(c, power) : plain(c, 0.9); m.blending = .transparent(opacity: picture.map { .init(scale: opacity, texture: .init($0)) } ?? .init(floatLiteral: opacity)); m.faceCulling = .none; if power > 0 { m.specular = 0.0; m.roughness = 1.0 } // light has no surface, so it must not reflect the sky
        return m
    }
}

extension Entity {
    @discardableResult func add(_ mesh: MeshResource, _ m: any Material, _ at: SIMD3<Float> = .zero, scale: SIMD3<Float> = .one, turn: simd_quatf = .init(angle: 0, axis: [0, 1, 0])) -> ModelEntity {
        let e = ModelEntity(mesh: mesh, materials: [m]); e.position = at; e.scale = scale; e.orientation = turn; addChild(e); return e
    }
}
