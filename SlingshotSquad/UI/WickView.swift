import MetalKit
import SwiftUI

/// Wick and the Lighthouse. On a phone it stands in your room; on a Mac, or if you'd rather sit still, it has its own sky.
struct WickView: View {
    @State var level: Int
    let leave: () -> Void
    @State private var game: WickGame?
    @State private var problem: String?
    @State private var inRoom = RoomSupport.available

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let game {
                #if os(iOS)
                if !inRoom { WantsBigScreen() }
                if inRoom { RoomView(game: game) } else if BigScreen.shared.connected { OnBigScreen { WickCanvas(game: game); WickHud(game: game, onTV: true).sofaSized() } } else { WickCanvas(game: game).ignoresSafeArea() }
                #else
                WickCanvas(game: game).ignoresSafeArea()
                #endif
                WickHud(game: game, leave: leave)
                if game.loading { Color.black.opacity(0.6).ignoresSafeArea(); ProgressView("Sailing to the next lighthouse").tint(.white).foregroundStyle(.white) }
            } else if let problem { Text(problem).foregroundStyle(.white).padding() } else { ProgressView("Building the island").tint(.white).foregroundStyle(.white) }
        }
        .overlay(alignment: .top) {
            if RoomSupport.available {
                Picker("Where to play", selection: $inRoom) { Text("In my room").tag(true); Text("At sea").tag(false) }.pickerStyle(.segmented).frame(width: 220).padding(.top, 14)
            }
        }
        .task(id: inRoom) {
            game?.sounds.stop(); game = nil; try? await Task.sleep(for: .milliseconds(80)) // let the loading message appear before the heavy work
            guard let device = MTLCreateSystemDefaultDevice() else { problem = "This device can't draw the game."; return }
            do { let g = try await WickGame(device: inRoom ? nil : device, level: level); guard !Task.isCancelled else { return }; g.sounds.start(); game = g } catch { problem = "The island didn't load: \(error.localizedDescription)" }
        }
        .onChange(of: game?.index) { if let i = game?.index { level = i } }
        .onDisappear { game?.sounds.stop() }
    }
}

private struct WickHud: View {
    let game: WickGame
    var onTV = false
    var leave: () -> Void = {}
    private let gold = Color(red: 1, green: 0.76, blue: 0.28), ember = Color(red: 1, green: 0.42, blue: 0.30)

    var body: some View {
        let h = game.hud
        VStack {
            HStack(alignment: .top) {
                HStack(spacing: 5) { ForEach(0..<3, id: \.self) { Image(systemName: "flame.fill").font(.title2).foregroundStyle($0 < h.hearts ? AnyShapeStyle(ember.gradient) : AnyShapeStyle(.white.opacity(0.25))) } }.accessibilityElement().accessibilityLabel("\(h.hearts) of 3 flames")
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Label("\(h.sparks)", systemImage: "sparkle").font(.title2.weight(.bold)).monospacedDigit().foregroundStyle(gold).contentTransition(.numericText()).accessibilityLabel("\(h.sparks) sparks")
                    HStack(spacing: 5) { ForEach(0..<3, id: \.self) { Image(systemName: $0 < h.embers ? "seal.fill" : "seal").foregroundStyle($0 < h.embers ? ember : .white.opacity(0.55)) } }.accessibilityElement().accessibilityLabel("\(h.embers) of 3 embers")
                }
            }
            if let note = h.note { Text(note).font(.headline).padding(.horizontal, 16).padding(.vertical, 8).background(.black.opacity(0.42), in: .capsule).padding(.top, 6).transition(.opacity) }
            if let foe = h.boss { HStack(spacing: 6) { Text("The Great Snuffer").font(.headline); ForEach(0..<3, id: \.self) { Capsule().fill($0 < foe ? Color(red: 0.72, green: 0.36, blue: 1) : .white.opacity(0.25)).frame(width: 34, height: 9) } }.padding(.top, 4).accessibilityElement().accessibilityLabel("The Great Snuffer, \(foe) hits left") }
            Spacer()
        }
        .padding(.horizontal, 26).padding(.vertical, 20).padding(.leading, 44).foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 5).allowsHitTesting(false)
        .animation(.snappy, value: h.note).animation(.snappy, value: h.sparks)
        #if os(iOS)
        .overlay { if !h.won && !onTV { TouchControls(game: game) } }
        #endif
        .overlay(alignment: .bottom) {
            if h.won {
                VStack(spacing: 12) {
                    Text(game.isLast ? "Every lamp is lit" : "The lamp is lit").font(.largeTitle.weight(.bold))
                    Text("\(h.seconds / 60):\(String(format: "%02d", h.seconds % 60)), \(h.sparks) of \(game.level.sparkTotal) sparks, \(h.embers) of 3 embers").font(.title3).monospacedDigit()
                    if game.isLast { Text("The Great Snuffer is gone and the whole coast can see again. \(game.progress.marks(.wick, of: Level.all.count)) of \(Level.all.count * 3) embers found.").multilineTextAlignment(.center).frame(maxWidth: 460) }
                    if !onTV { EndButtons(next: game.isLast ? nil : "Next lighthouse", again: "Climb again", tint: ember, goOn: game.next, repeatIt: game.restart, levels: leave) }
                }
                .foregroundStyle(.white).padding(24).background(.black.opacity(0.5), in: .rect(cornerRadius: 22)).padding(.bottom, 26)
            }
        }
        #if os(macOS)
        .overlay(alignment: .bottomLeading) { if h.seconds < 8 && !h.won && game.index == 0 { Text("Arrow keys or WASD to run, space to jump and again in the air. Drag to look around.").font(.callout).foregroundStyle(.white).shadow(radius: 4).padding(22) } }
        #endif
    }
}

#if os(iOS)
/// A stick that appears under your left thumb and a jump button under your right.
struct TouchControls: View {
    let game: WickGame
    @State private var base: CGPoint?
    @State private var knob = CGSize.zero
    @State private var pressing = false
    private let reach: CGFloat = 52

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.contentShape(.rect)
                .overlay { GeometryReader { box in let at = base ?? CGPoint(x: 110, y: box.size.height - 96)
                    Circle().fill(.white.opacity(base == nil ? 0.12 : 0.18)).stroke(.white.opacity(0.35), lineWidth: 1.5).frame(width: 118, height: 118).overlay { Circle().fill(.white.opacity(0.65)).frame(width: 52, height: 52).offset(knob) }.position(at) } }
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).onChanged { g in
                    if base == nil { base = g.startLocation }
                    let l = max(hypot(g.translation.width, g.translation.height), 0.001), k = min(l, reach) / l; knob = CGSize(width: g.translation.width * k, height: g.translation.height * k); game.stick = [Float(knob.width / reach), Float(-knob.height / reach)]
                }.onEnded { _ in base = nil; knob = .zero; game.stick = .zero })
                .accessibilityLabel("Move")
            Color.clear.contentShape(.rect)
                .overlay(alignment: .bottomTrailing) { Circle().fill(.white.opacity(pressing ? 0.45 : 0.2)).stroke(.white.opacity(0.45), lineWidth: 1.5).frame(width: 96, height: 96).overlay { Image(systemName: "arrow.up").font(.title.weight(.bold)).foregroundStyle(.white) }.scaleEffect(pressing ? 0.93 : 1).padding(.trailing, 46).padding(.bottom, 46) }
                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if !pressing { pressing = true; game.jump = true } }.onEnded { _ in pressing = false; game.jump = false })
                .accessibilityLabel("Jump").accessibilityAddTraits(.isButton)
        }
        .onDisappear { game.stick = .zero; game.jump = false }
    }
}
#endif

/// Draws the game with its own sky. On a Mac it also listens to the keyboard and the mouse.
final class WickSurface: MTKView, MTKViewDelegate {
    let game: WickGame
    private var last: CFTimeInterval = 0
    private let room = DispatchSemaphore(value: 2)

    init(game: WickGame) {
        self.game = game; super.init(frame: .zero, device: MTLCreateSystemDefaultDevice()); colorPixelFormat = .bgra8Unorm; framebufferOnly = false; preferredFramesPerSecond = 60; delegate = self
        #if os(macOS)
        colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        #endif
    }
    required init(coder: NSCoder) { fatalError("made in code only") }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard room.wait(timeout: .now()) == .success else { return }; guard let d = currentDrawable else { room.signal(); return }
        let now = CACurrentMediaTime(), dt = last == 0 ? 1 / 60 : min(now - last, 1 / 20); last = now; Speed.count(d.texture)
        do { if try game.draw(to: d.texture, dt: Float(dt), present: d, finished: { [room] in room.signal() }) == nil { room.signal() } } catch { room.signal() }
    }

    #if os(macOS)
    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); window?.makeFirstResponder(self) }
    private func key(_ e: NSEvent) -> Character? { switch e.keyCode { case 123: "a"; case 124: "d"; case 125: "s"; case 126: "w"; default: e.charactersIgnoringModifiers?.lowercased().first { "wasd ".contains($0) } } }
    override func keyDown(with e: NSEvent) { if let k = key(e) { game.keys.insert(k) } else { super.keyDown(with: e) } }
    override func keyUp(with e: NSEvent) { if let k = key(e) { game.keys.remove(k) } else { super.keyUp(with: e) } }
    override func resignFirstResponder() -> Bool { game.keys = []; return super.resignFirstResponder() }
    override func mouseDown(with e: NSEvent) { window?.makeFirstResponder(self) }
    override func mouseDragged(with e: NSEvent) { game.turnView -= Float(e.deltaX) * 0.006 }
    #endif
}

/// Prints frames per second when the app is started with -showSpeed.
@MainActor enum Speed {
    private static let on = ProcessInfo.processInfo.arguments.contains("-showSpeed"); private static var drawn = 0, since: CFTimeInterval = 0
    static func count(_ t: MTLTexture) { guard on else { return }; drawn += 1; let now = CACurrentMediaTime(); if now - since >= 2 { FileHandle.standardError.write(Data(String(format: "%.0f fps at %dx%d\n", Double(drawn) / (now - since), t.width, t.height).utf8)); drawn = 0; since = now } }
}

#if os(macOS)
private struct WickCanvas: NSViewRepresentable {
    let game: WickGame
    func makeNSView(context: Context) -> WickSurface { WickSurface(game: game) }
    func updateNSView(_ v: WickSurface, context: Context) {}
}
#else
private struct WickCanvas: UIViewRepresentable {
    let game: WickGame
    func makeUIView(context: Context) -> WickSurface { WickSurface(game: game) }
    func updateUIView(_ v: WickSurface, context: Context) {}
}
#endif
