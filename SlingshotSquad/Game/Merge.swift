import RealityKit
import simd

/// Joins things that never move into one mesh per material, so the Mac draws a handful of objects where there were hundreds.
@MainActor
enum Merge {
    private static func key(_ m: PhysicallyBasedMaterial) -> String {
        "\(m.baseColor.tint)|\(m.baseColor.texture.map { ObjectIdentifier($0.resource).hashValue } ?? 0)|\(m.normal.texture.map { ObjectIdentifier($0.resource).hashValue } ?? 0)|\(m.textureCoordinateTransform.scale)|\(m.roughness.scale)|\(m.metallic.scale)|\(m.emissiveColor.color)|\(m.emissiveIntensity)|\(m.faceCulling)"
    }

    static func flatten(_ source: Entity) -> Entity {
        struct Pile { var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], t: [SIMD2<Float>] = [], ix: [UInt32] = [], m: PhysicallyBasedMaterial }
        var piles: [String: Pile] = [:]; let out = Entity(); out.transform = source.transform
        source.visit { e in
            if let l = e.components[PointLightComponent.self] { let k = Entity(); k.components.set(l); k.position = e.position(relativeTo: source); out.addChild(k) }
            guard let model = e.components[ModelComponent.self], let m = model.materials.first as? PhysicallyBasedMaterial else { return }
            let to = e.transformMatrix(relativeTo: source), turn = simd_float3x3(to.columns.0.xyz, to.columns.1.xyz, to.columns.2.xyz), id = key(m); var pile = piles[id] ?? Pile(m: m)
            for part in model.mesh.contents.models.flatMap({ Array($0.parts) }) {
                let base = UInt32(pile.p.count), pos = part.positions.elements
                pile.p += pos.map { (to * SIMD4($0, 1)).xyz }; pile.n += part.normals?.elements.map { simd_normalize(turn * $0) } ?? pos.map { _ in [0, 1, 0] }
                pile.t += part.textureCoordinates?.elements ?? pos.map { _ in .zero }; pile.ix += part.triangleIndices?.elements.map { $0 + base } ?? []
            }
            piles[id] = pile
        }
        for (_, q) in piles where !q.ix.isEmpty {
            var d = MeshDescriptor(); d.positions = .init(q.p); d.normals = .init(q.n); d.textureCoordinates = .init(q.t); d.primitives = .triangles(q.ix)
            if let mesh = try? MeshResource.generate(from: [d]) { out.addChild(ModelEntity(mesh: mesh, materials: [q.m])) }
        }
        return out
    }
}

extension SIMD4 where Scalar == Float { var xyz: SIMD3<Float> { [x, y, z] } }
