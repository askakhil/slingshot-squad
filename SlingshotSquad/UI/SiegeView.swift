import MetalKit
import SwiftUI

/// The game screen: the 3D picture with the score on top.
struct SiegeView: View {
    @State private var game: Siege?
    @State private var problem: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let game {
                #if os(iOS)
                if BigScreen.shared.connected { OnBigScreen { SiegeSurface(game: game) }.overlay { SiegePad(game: game) } } else { SiegeCanvas(game: game).ignoresSafeArea() }
                #else
                SiegeCanvas(game: game).ignoresSafeArea()
                #endif
                ScoreView(game: game)
            } else if let problem {
                Text(problem).foregroundStyle(.white).padding()
            } else {
                ProgressView("Setting up the rooftop").tint(.white).foregroundStyle(.white)
            }
        }
        .onDisappear { game?.sounds.stop() }
        .task {
            guard game == nil else { return }; try? await Task.sleep(for: .milliseconds(80))
            guard let device = MTLCreateSystemDefaultDevice() else { problem = "This device can't draw the game."; return }
            do { let g = try await Siege(device: device); g.sounds.start(); game = g } catch { problem = "The rooftop didn't load: \(error.localizedDescription)" }
        }
    }
}

#if os(iOS)
/// The phone as a trackpad while the picture is on the glasses or the TV: touch to aim, drag back, let go.
private struct SiegePad: View {
    let game: Siege
    var body: some View {
        GeometryReader { box in
            Color.clear.contentShape(.rect).gesture(DragGesture(minimumDistance: 0).onChanged { g in
                if g.translation == .zero { game.aim(x: Float(g.location.x / box.size.width), y: Float(g.location.y / box.size.height)) } else { let full = box.size.height * 0.38; game.stretch([Float(g.translation.width / full), Float(g.translation.height / full)]) }
            }.onEnded { _ in game.release() })
        }
        .overlay { if game.pull == 0 && game.round.state == .playing { Text("Touch to aim, drag back, let go").foregroundStyle(.white.opacity(0.6)).allowsHitTesting(false) } }
    }
}
#endif

private struct ScoreView: View {
    let game: Siege

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(game.round.down) of \(game.round.pieces) down").font(.title2.weight(.semibold)).monospacedDigit()
                    if game.round.used == 0 { Text("Drag back to pull, let go to fire. Hit the red drum.").font(.callout).opacity(0.85) }
                }
                Spacer()
                HStack(spacing: 7) {
                    ForEach(0..<game.round.shots, id: \.self) { i in Circle().fill(i < game.round.left ? Color(red: 1, green: 0.74, blue: 0.2) : .white.opacity(0.22)).frame(width: 14, height: 14) }
                }
                .accessibilityElement().accessibilityLabel("\(game.round.left) shots left").padding(.top, 7)
            }
            Spacer()
            if game.pull > 0.001 {
                Capsule().fill(.white.opacity(0.2)).frame(width: 220, height: 6).overlay(alignment: .leading) { Capsule().fill(Color(red: 1, green: 0.74, blue: 0.2)).frame(width: 220 * CGFloat(game.pull)) }
            }
        }
        .padding(24).padding(.leading, 44).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 6).allowsHitTesting(false)
        .overlay {
            if game.round.state != .playing {
                VStack(spacing: 14) {
                    Text(game.round.state == .won ? "Tower down" : "Still standing").font(.largeTitle.weight(.bold))
                    if game.round.state == .won { HStack { ForEach(0..<3, id: \.self) { Image(systemName: $0 < game.round.stars ? "star.fill" : "star") } }.font(.title).foregroundStyle(Color(red: 1, green: 0.74, blue: 0.2)).accessibilityLabel("\(game.round.stars) of 3 stars") }
                    else { Text("\(game.round.down) of \(game.round.pieces) pieces down").font(.title3) }
                    Button("Play again") { game.restart() }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                }
                .foregroundStyle(.white).padding(32).background(.black.opacity(0.55), in: .rect(cornerRadius: 22))
            }
        }
    }
}

/// Draws the game and turns mouse or touch into aiming and pulling.
final class SiegeSurface: MTKView, MTKViewDelegate {
    let game: Siege
    private var last: CFTimeInterval = 0, from = CGPoint.zero
    private let room = DispatchSemaphore(value: 2)

    init(game: Siege) {
        self.game = game; super.init(frame: .zero, device: MTLCreateSystemDefaultDevice())
        colorPixelFormat = .bgra8Unorm; framebufferOnly = false; preferredFramesPerSecond = 60; delegate = self
        #if os(macOS)
        colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        #endif
    }
    required init(coder: NSCoder) { fatalError("made in code only") }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard room.wait(timeout: .now()) == .success else { return }
        guard let d = currentDrawable else { room.signal(); return }
        let now = CACurrentMediaTime(), dt = last == 0 ? 1 / 60 : min(now - last, 1 / 20); last = now
        Speed.count(d.texture)
        do { try game.draw(to: d.texture, dt: Float(dt), present: d) { [room] in room.signal() } } catch { room.signal() }
    }

    private func point(_ p: CGPoint) { game.aim(x: Float(p.x / max(bounds.width, 1)), y: Float(p.y / max(bounds.height, 1))) }
    private func pull(_ p: CGPoint) { let full = Float(max(bounds.height, 1)) * 0.38; game.stretch([Float(p.x - from.x) / full, Float(p.y - from.y) / full]) }

    #if os(macOS)
    override var isFlipped: Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseMoved(with e: NSEvent) { point(convert(e.locationInWindow, from: nil)) }
    override func mouseDown(with e: NSEvent) { from = convert(e.locationInWindow, from: nil) }
    override func mouseDragged(with e: NSEvent) { pull(convert(e.locationInWindow, from: nil)) }
    override func mouseUp(with e: NSEvent) { game.release() }
    #else
    // One finger: touch where you want to shoot, then drag back.
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { guard let p = t.first?.location(in: self) else { return }; from = p; point(p) }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { if let p = t.first?.location(in: self) { pull(p) } }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { game.release() }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { game.stretch(.zero); game.release() }
    #endif
}

#if os(macOS)
private struct SiegeCanvas: NSViewRepresentable {
    let game: Siege
    func makeNSView(context: Context) -> SiegeSurface { SiegeSurface(game: game) }
    func updateNSView(_ v: SiegeSurface, context: Context) {}
}
#else
private struct SiegeCanvas: UIViewRepresentable {
    let game: Siege
    func makeUIView(context: Context) -> SiegeSurface { SiegeSurface(game: game) }
    func updateUIView(_ v: SiegeSurface, context: Context) {}
}
#endif
