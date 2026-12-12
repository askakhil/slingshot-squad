import SwiftUI

@main
struct SlingshotSquadApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                #if os(macOS)
                .frame(minWidth: 900, minHeight: 520)
                #endif
        }
    }
}
