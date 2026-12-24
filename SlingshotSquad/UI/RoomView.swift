import SwiftUI
#if os(iOS)
import ARKit
import Combine
import RealityKit

enum RoomSupport { static var available: Bool { ARWorldTrackingConfiguration.isSupported } }

/// Puts the island on your floor or table. Walk around it; the camera is you.
struct RoomView: View {
    let game: WickGame
    @State private var room = RoomState()

    var body: some View {
        ZStack {
            RoomCanvas(game: game, room: room).ignoresSafeArea()
            if !room.placed {
                VStack(spacing: 14) {
                    Spacer()
                    if let p = room.problem { Text(p).multilineTextAlignment(.center) } else { Text(room.found ? "Pick a size, then put it down" : "Point at the floor or a table and move the phone slowly") }
                    if room.found && room.problem == nil {
                        Picker("Size", selection: $room.size) { ForEach(RoomState.Size.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).frame(width: 300)
                        Button("Put it here") { room.wantsPlacing = true }.buttonStyle(.borderedProminent).controlSize(.large)
                    }
                }
                .font(.headline).foregroundStyle(.white).shadow(radius: 5).padding(.bottom, 26).frame(maxWidth: .infinity).background(Color.black.opacity(0.001)) // covers the game controls until the island is down
            }
        }
        .overlay(alignment: .bottom) { if room.placed && !game.hud.won { Button("Move it", systemImage: "arrow.up.and.down.and.arrow.left.and.right") { room.placed = false }.labelStyle(.iconOnly).buttonStyle(.bordered).tint(.white).padding(.bottom, 14) } }
    }
}

@MainActor @Observable final class RoomState {
    enum Size: String, CaseIterable { case table = "Table", floor = "Floor", giant = "Giant"; var block: Float { switch self { case .table: 0.026; case .floor: 0.05; case .giant: 0.14 } } } // metres per block; the island is 20 blocks across
    var size = Size.table
    var found = false
    var placed = false
    var wantsPlacing = false
    var problem: String?
}

private struct RoomCanvas: UIViewRepresentable {
    let game: WickGame, room: RoomState
    func makeCoordinator() -> RoomDriver { RoomDriver(game: game, room: room) }
    func makeUIView(context: Context) -> ARView { context.coordinator.makeView() }
    func updateUIView(_ v: ARView, context: Context) {}
    static func dismantleUIView(_ v: ARView, coordinator: RoomDriver) { coordinator.stop() }
}

@MainActor final class RoomDriver: NSObject, ARSessionDelegate {
    private let game: WickGame, room: RoomState
    private var view: ARView?, updates: (any Cancellable)?, holder = AnchorEntity(world: .zero), pin: ARAnchor?
    private var spot = SIMD3<Float>.zero, turn: Float = 0, scale: Float = 0.026

    init(game: WickGame, room: RoomState) { self.game = game; self.room = room }

    func makeView() -> ARView {
        let v = ARView(frame: .zero); view = v
        #if !targetEnvironment(simulator)
        v.automaticallyConfigureSession = false; let c = ARWorldTrackingConfiguration(); c.planeDetection = [.horizontal]; c.environmentTexturing = .automatic
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) { c.frameSemantics.insert(.personSegmentationWithDepth) } // hands pass in front of the island
        v.session.delegate = self; v.session.run(c)
        #endif
        v.renderOptions.insert(.disableMotionBlur); v.renderOptions.insert(.disableDepthOfField)
        // an invisible floor: it catches the island's shadow and hides what is under the water
        let floor = ModelEntity(mesh: .generatePlane(width: 60, depth: 60), materials: [OcclusionMaterial(receivesDynamicLighting: true)]); floor.position.y = -0.455; game.world.root.addChild(floor)
        if let sun = game.world.root.findEntity(named: "sun") { sun.components[DirectionalLightComponent.self]?.intensity = 2600; sun.components.set(DirectionalLightComponent.Shadow(maximumDistance: 5, depthBias: 1)) }
        holder.addChild(game.world.root); holder.isEnabled = false; v.scene.addAnchor(holder)
        updates = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in MainActor.assumeIsolated { self?.frame(Float(e.deltaTime)) } }
        return v
    }

    func stop() { updates?.cancel(); view?.session.pause(); game.world.root.removeFromParent(); view = nil }

    private func frame(_ dt: Float) {
        guard let view else { return }; let eye = view.cameraTransform
        if !room.placed { search(view, eye, dt) }
        scale += (room.size.block - scale) * min(dt * 10, 1); let root = game.world.root; root.scale = SIMD3(repeating: scale); root.position.y = 0.455 * scale
        guard room.placed else { return }
        let look = simd_act(holder.orientation(relativeTo: nil).inverse, simd_act(eye.rotation, [0, 0, -1])), up = simd_act(holder.orientation(relativeTo: nil).inverse, simd_act(eye.rotation, [0, 1, 0]))
        var f = SIMD2(look.x, look.z); if simd_length(f) < 0.35 { f = SIMD2(up.x, up.z) }; f = simd_length(f) > 0.01 ? simd_normalize(f) : [0, -1] // looking straight down, "forward" is the top of the screen
        game.advance(dt, forward: f, view: eye.rotation)
    }

    private func search(_ view: ARView, _ eye: Transform, _ dt: Float) {
        if let pin { view.session.remove(anchor: pin); self.pin = nil }
        guard let hit = view.raycast(from: CGPoint(x: view.bounds.midX, y: view.bounds.midY), allowing: .estimatedPlane, alignment: .horizontal).first else { return }
        let p = hit.worldTransform.columns.3.xyz; spot = room.found ? spot + (p - spot) * min(dt * 8, 1) : p; turn = atan2(eye.translation.x - spot.x, eye.translation.z - spot.z)
        room.found = true; holder.isEnabled = true; holder.setPosition(spot, relativeTo: nil); holder.setOrientation(simd_quatf(angle: turn, axis: [0, 1, 0]), relativeTo: nil)
        if room.wantsPlacing { room.wantsPlacing = false; room.placed = true; let a = ARAnchor(name: "island", transform: holder.transformMatrix(relativeTo: nil)); pin = a; view.session.add(anchor: a) }
    }

    // ARKit keeps improving its idea of the room; follow the pinned spot as it does.
    nonisolated func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) { let moved = anchors.map { ($0.identifier, $0.transform) }; MainActor.assumeIsolated { if let pin, let m = moved.first(where: { $0.0 == pin.identifier }) { holder.setTransformMatrix(m.1, relativeTo: nil) } } }
    nonisolated func session(_ session: ARSession, didFailWithError error: Error) { let denied = (error as? ARError)?.code == .cameraUnauthorized; MainActor.assumeIsolated { room.placed = false; room.problem = denied ? "The camera is off for this app. Turn it on in Settings, or play at sea." : "The room view stopped. Try again, or play at sea." } }
}
#else
enum RoomSupport { static let available = false }
#endif
