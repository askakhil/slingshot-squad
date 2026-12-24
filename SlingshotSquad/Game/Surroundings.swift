import CoreGraphics
import Foundation
import Metal
import RealityKit
import simd

/// Photographs the backdrop in six directions from the middle of the roof and unrolls it into one all-round picture.
@MainActor
enum Surroundings {
    static func photograph(_ roof: Rooftop, device: MTLDevice, side: Int = 768) async throws -> CGImage {
        let r = try RealityRenderer(); roof.backdrop.removeFromParent(); r.entities.append(roof.backdrop)
        r.lighting.resource = try await EnvironmentResource(equirectangular: roof.sky); r.cameraSettings.antialiasing = .multisample4X; r.cameraSettings.isToneMappingEnabled = false
        let sun = Entity(); sun.components.set(DirectionalLightComponent(color: .init(red: 1, green: 0.62, blue: 0.36, alpha: 1), intensity: 5200)); sun.look(at: .zero, from: Rooftop.sun * 20, relativeTo: nil); r.entities.append(sun)
        let cam = Entity(); cam.components.set(PerspectiveCameraComponent(near: 0.5, far: 9000, fieldOfViewInDegrees: 90)); cam.position = [0, 1.7, 0]; r.entities.append(cam); r.activeCamera = cam
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: side, height: side, mipmapped: false); d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared
        let t = device.makeTexture(descriptor: d)!, done = device.makeSharedEvent()!; var n: UInt64 = 0
        let looks: [(SIMD3<Float>, SIMD3<Float>)] = [([0, 0, -1], [0, 1, 0]), ([1, 0, 0], [0, 1, 0]), ([0, 0, 1], [0, 1, 0]), ([-1, 0, 0], [0, 1, 0]), ([0, 1, 0], [0, 0, 1]), ([0, -1, 0], [0, 0, -1])]
        var faces: [[Float16]] = []
        for (f, u) in looks {
            cam.look(at: cam.position + f, from: cam.position, upVector: u, relativeTo: nil)
            for _ in 0..<(faces.isEmpty ? 6 : 2) { n += 1; try r.updateAndRender(deltaTime: 0, cameraOutput: .init(.singleProjection(colorTexture: t)), whenScheduled: { _ in }, onComplete: { _ in }, actionsBeforeRender: [], actionsAfterRender: [.signal(done, value: n)]); _ = await done.valueSignaled(n) }
            var px = [Float16](repeating: 0, count: side * side * 4); t.getBytes(&px, bytesPerRow: side * 8, from: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0); faces.append(px)
        }
        roof.backdrop.removeFromParent(); roof.root.addChild(roof.backdrop)
        let shots = faces
        return Paint.image(2048, 1024) { u, v in
            let a = (u - 0.5) * 2 * Float.pi, e = (0.5 - v) * Float.pi, d = SIMD3(sin(a) * cos(e), sin(e), -cos(a) * cos(e)); var best = 0, most: Float = -1
            for (i, l) in looks.enumerated() where simd_dot(l.0, d) > most { most = simd_dot(l.0, d); best = i }
            let (f, up) = looks[best], right = simd_cross(f, up), x = simd_dot(d, right) / most * 0.5 + 0.5, y = 0.5 - simd_dot(d, up) / most * 0.5
            let k = (min(side - 1, max(0, Int(y * Float(side)))) * side + min(side - 1, max(0, Int(x * Float(side))))) * 4, p = shots[best], c = SIMD3(Float(p[k]), Float(p[k + 1]), Float(p[k + 2]))
            let s = simd_max(c, .zero); return SIMD4(SIMD3(pow(s.x, 1 / 2.2), pow(s.y, 1 / 2.2), pow(s.z, 1 / 2.2)), 1)
        }
    }
}
