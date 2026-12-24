import SwiftUI

/// Pick a game.
struct ContentView: View {
    typealias Game = Progress.Game
    @State private var playing: Game? = ProcessInfo.processInfo.arguments.firstIndex(of: "-play").flatMap { i in ProcessInfo.processInfo.arguments.dropFirst(i + 1).first }.flatMap(Game.init)
    @State private var level: Int? = { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-level").flatMap { a.dropFirst($0 + 1).first }.flatMap { Int($0) } }() // counted from 1
    @State private var tv = false
    @State private var testing = false
    @State private var settings = false

    var body: some View {
        ZStack {
            switch (playing, level) {
            case (.wick, let n?): WickView(level: min(max(n - 1, 0), Level.all.count - 1)) { level = nil }
            case (.siege, let n?): SiegeView(level: min(max(n - 1, 0), Tower.all.count - 1)) { level = nil }
            case (let g?, nil): LevelsView(kind: g) { level = $0 + 1 }
            case (nil, _): menu
            }
        }
        .overlay(alignment: .topLeading) { if playing != nil { Button("Back", systemImage: "chevron.left") { if level != nil { level = nil } else { playing = nil } }.labelStyle(.iconOnly).buttonStyle(.bordered).tint(.white).padding(16) } }
        .sheet(isPresented: $settings) { SettingsView() }.sheet(isPresented: $tv) { TVHelp() }
        .sheet(isPresented: $testing) {
            NavigationStack { ControllerReadoutView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { testing = false } } } }
                #if os(macOS)
                .frame(minWidth: 820, minHeight: 480)
                #endif
        }
    }

    private var menu: some View {
        HStack(spacing: 0) {
            card(.wick, "WickCard", "Wick and the Lighthouse", "Four lighthouses, and something guarding the last lamp")
            card(.siege, "SiegeCard", "Slingshot Siege", "Six towers, bombs, and too many red drums")
        }
        .ignoresSafeArea().background(.black)
        .overlay(alignment: .topTrailing) { HStack { Button("Show on TV", systemImage: "tv") { tv = true }; Button("Settings", systemImage: "gearshape") { settings = true }; Button("Controller test", systemImage: "gamecontroller") { testing = true } }.labelStyle(.iconOnly).buttonStyle(.bordered).tint(.white).padding(20) }
    }

    private func card(_ g: Game, _ picture: String, _ name: String, _ line: String) -> some View {
        Button { level = nil; playing = g } label: {
            Color.clear.overlay { Image(picture).resizable().scaledToFill() }.clipped()
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 4) { Text(name).font(.title.weight(.bold)); Text(line).font(.headline).fontWeight(.regular) }.foregroundStyle(.white).multilineTextAlignment(.leading).padding(28) }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ContentView()
}
