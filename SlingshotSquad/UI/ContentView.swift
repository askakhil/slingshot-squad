import SwiftUI

/// Pick a game.
struct ContentView: View {
    enum Game: String { case wick, siege }
    @State private var playing: Game? = ProcessInfo.processInfo.arguments.firstIndex(of: "-play").flatMap { i in ProcessInfo.processInfo.arguments.dropFirst(i + 1).first }.flatMap(Game.init)
    @State private var testing = false
    @State private var settings = false

    var body: some View {
        ZStack {
            switch playing {
            case .wick: WickView()
            case .siege: SiegeView()
            case nil: menu
            }
        }
        .overlay(alignment: .topLeading) { if playing != nil { Button("All games", systemImage: "chevron.left") { playing = nil }.labelStyle(.iconOnly).buttonStyle(.bordered).tint(.white).padding(16) } }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $testing) {
            NavigationStack { ControllerReadoutView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { testing = false } } } }
                #if os(macOS)
                .frame(minWidth: 820, minHeight: 480)
                #endif
        }
    }

    private var menu: some View {
        HStack(spacing: 0) {
            card(.wick, "WickCard", "Wick and the Lighthouse", RoomSupport.available ? "Climb a lighthouse that stands in your room" : "Climb up and relight the lamp")
            card(.siege, "SiegeCard", "Slingshot Siege", "Five shots to bring the tower down")
        }
        .ignoresSafeArea().background(.black)
        .overlay(alignment: .topTrailing) { HStack { Button("Settings", systemImage: "gearshape") { settings = true }; Button("Controller test", systemImage: "gamecontroller") { testing = true } }.labelStyle(.iconOnly).buttonStyle(.bordered).tint(.white).padding(20) }
    }

    private func card(_ g: Game, _ picture: String, _ name: String, _ line: String) -> some View {
        Button { playing = g } label: {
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
