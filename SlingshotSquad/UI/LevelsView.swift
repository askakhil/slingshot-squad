import GameController
import SwiftUI

/// Choose a level. Finishing one opens the next; the marks under each are your best so far.
struct LevelsView: View {
    let kind: Progress.Game
    let open: (Int) -> Void
    @State private var picked = 0
    @FocusState private var focused: Bool
    private var progress: Progress { .shared }

    private var names: [String] { kind == .wick ? Level.all.map(\.name) : Tower.all.map(\.name) }
    private var title: String { kind == .wick ? "Wick and the Lighthouse" : "Slingshot Siege" }
    private var tint: Color { kind == .wick ? Color(red: 1, green: 0.42, blue: 0.30) : Color(red: 1, green: 0.74, blue: 0.2) }
    private var mark: String { kind == .wick ? "seal" : "star" }

    var body: some View {
        GeometryReader { box in
            let tall = min(box.size.height * 0.56, 420), wide = max(tall * 0.78, (box.size.width - 72 - 18 * CGFloat(names.count - 1)) / CGFloat(names.count))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.largeTitle.weight(.bold))
                    Spacer()
                    Label("\(progress.marks(kind, of: names.count)) of \(names.count * 3) \(kind == .wick ? "embers" : "stars")", systemImage: mark + ".fill").font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
                }
                .padding(.leading, 84).padding(.trailing, 36).padding(.top, 22)
                Spacer(minLength: 12)
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 18) { ForEach(names.indices, id: \.self) { i in card(i, wide, tall).id(i) } }.padding(.horizontal, 36).padding(.vertical, 14) }
                        .onChange(of: picked, initial: true) { withAnimation(.snappy) { reader.scrollTo(picked, anchor: .center) } }
                }
                Spacer(minLength: 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(.white)
        .background { Color.black.overlay { Image("\(kind.rawValue)\(picked)").resizable().scaledToFill().blur(radius: 40, opaque: true) }.overlay(.black.opacity(0.5)).clipped().ignoresSafeArea().animation(.easeInOut(duration: 0.4), value: picked) }
        .focusable().focusEffectDisabled().focused($focused)
        .onKeyPress(.leftArrow) { move(-1); return .handled }.onKeyPress(.rightArrow) { move(1); return .handled }.onKeyPress(.return) { start(picked); return .handled }
        .onAppear { picked = progress.upNext(kind, of: names.count); focused = true }
        .task { await followPad() }
    }

    private func move(_ d: Int) { picked = min(max(picked + d, 0), names.count - 1) }
    private func start(_ i: Int) { if progress.isOpen(kind, i) { open(i) } }

    /// Left, right and A on a controller.
    private func followPad() async {
        var was = SIMD2<Float>(0, 1) // counts as held until let go, so the press that brought you here isn't used twice
        while !Task.isCancelled {
            if let pad = GCController.current?.extendedGamepad { let x = pad.dpad.xAxis.value + pad.leftThumbstick.xAxis.value, now = SIMD2<Float>(abs(x) > 0.5 ? (x > 0 ? 1 : -1) : 0, pad.buttonA.isPressed ? 1 : 0); if now.x != 0 && was.x == 0 { move(Int(now.x)) }; if now.y == 1 && was.y == 0 { start(picked) }; was = now }
            try? await Task.sleep(for: .milliseconds(30))
        }
    }

    private func card(_ i: Int, _ wide: CGFloat, _ tall: CGFloat) -> some View {
        let isOpen = progress.isOpen(kind, i), best = progress.best(kind, i)
        return Button { picked = i; start(i) } label: {
            Color.clear.overlay { Image("\(kind.rawValue)\(i)").resizable().scaledToFill().saturation(isOpen ? 1 : 0).brightness(isOpen ? 0 : -0.15) }.clipped()
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .topTrailing) { if !isOpen { Image(systemName: "lock.fill").font(.title2).foregroundStyle(.white.opacity(0.85)).padding(16) } }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(names[i]).font(.title3.weight(.bold)).multilineTextAlignment(.leading)
                        if let best { HStack(spacing: 4) { ForEach(0..<3, id: \.self) { Image(systemName: $0 < best.marks ? mark + ".fill" : mark).foregroundStyle($0 < best.marks ? tint : .white.opacity(0.6)) }; if let s = best.seconds { Text("\(s / 60):\(String(format: "%02d", s % 60))").monospacedDigit().padding(.leading, 6) } }.font(.subheadline.weight(.semibold)) }
                        else { Text(isOpen ? "Not finished yet" : "Finish \(names[i - 1]) first").font(.subheadline).opacity(0.85).multilineTextAlignment(.leading) }
                    }
                    .padding(16)
                }
                .frame(width: wide, height: tall).clipShape(.rect(cornerRadius: 20))
                .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(picked == i ? tint : .white.opacity(0.18), lineWidth: picked == i ? 3 : 1) }
                .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain).accessibilityLabel("\(names[i]), \(best.map { "\($0.marks) of 3" } ?? (isOpen ? "not finished" : "locked"))")
    }
}

/// The buttons at the end of a level.
struct EndButtons: View {
    let next: String?, again: String, tint: Color
    let goOn: () -> Void, repeatIt: () -> Void, levels: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button("All levels", action: levels).buttonStyle(.bordered).tint(.white)
            if let next { Button(again, action: repeatIt).buttonStyle(.bordered).tint(.white); Button(next, action: goOn).buttonStyle(.borderedProminent).tint(tint).keyboardShortcut(.defaultAction) }
            else { Button(again, action: repeatIt).buttonStyle(.borderedProminent).tint(tint).keyboardShortcut(.defaultAction) }
        }
        .controlSize(.large)
    }
}
