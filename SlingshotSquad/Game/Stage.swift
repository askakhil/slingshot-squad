import CoreGraphics
import Metal
import RealityKit
import simd

/// Draws a RealityKit world into a texture with the film look on top. Both games use it whenever they are not in AR.
@MainActor
final class Stage {
    let device: MTLDevice, renderer: RealityRenderer, camera = Entity(), look: Look
    private var targets: [MTLTexture] = [], frame: UInt64 = 0
    private let done: MTLSharedEvent

    init(device: MTLDevice, light: CGImage, view: Float) async throws {
        self.device = device; look = try Look(device: device); done = device.makeSharedEvent()!; renderer = try RealityRenderer()
        renderer.lighting.resource = try await EnvironmentResource(equirectangular: light)
        renderer.cameraSettings.antialiasing = .multisample4X; renderer.cameraSettings.isToneMappingEnabled = false
        camera.components.set(PerspectiveCameraComponent(near: 0.05, far: 9000, fieldOfViewInDegrees: view)); renderer.entities.append(camera); renderer.activeCamera = camera
    }

    /// `output` must be writable from a compute shader.
    @discardableResult func draw(to output: MTLTexture, dt: Float, clock: Float, present: MTLDrawable? = nil, finished: (@Sendable () -> Void)? = nil) throws -> MTLCommandBuffer {
        if targets.first?.width != output.width || targets.first?.height != output.height {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: output.width, height: output.height, mipmapped: false); d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private; targets = (0..<3).map { _ in device.makeTexture(descriptor: d)! }
        }
        frame += 1; let t = targets[Int(frame % 3)]
        try renderer.updateAndRender(deltaTime: Double(dt), cameraOutput: .init(.singleProjection(colorTexture: t)), whenScheduled: { _ in }, onComplete: { _ in }, actionsBeforeRender: [], actionsAfterRender: [.signal(done, value: frame)])
        return look.apply(t, to: output, time: clock.truncatingRemainder(dividingBy: 7), after: done, value: frame, present: present, finished: finished)
    }
}
