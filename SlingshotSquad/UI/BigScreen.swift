import SwiftUI
#if os(iOS)
import UIKit

/// A second screen on the phone: glasses on the USB-C port, a TV on a cable, or a TV over AirPlay.
/// The game goes there full size and the phone keeps the controls. With nothing to show, iOS mirrors the phone as usual.
@MainActor @Observable
final class BigScreen {
    static let shared = BigScreen()
    private(set) var connected = false
    @ObservationIgnored private var scene: UIWindowScene?
    @ObservationIgnored private var window: UIWindow?

    fileprivate func attach(_ s: UIWindowScene) { scene = s; connected = true }
    fileprivate func detach() { window = nil; scene = nil; connected = false }

    func show(_ view: some View) {
        guard let scene else { return }; let w = UIWindow(windowScene: scene); w.rootViewController = UIHostingController(rootView: AnyView(view)); w.isHidden = false; window = w
    }
    func clear() { window?.isHidden = true; window = nil }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ app: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role); if session.role == .windowExternalDisplayNonInteractive { c.delegateClass = BigScreenDelegate.self }; return c
    }
}

final class BigScreenDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) { if let s = scene as? UIWindowScene { BigScreen.shared.attach(s) } }
    func sceneDidDisconnect(_ scene: UIScene) { BigScreen.shared.detach() }
}

/// Asks iOS for the TV while a game is on screen. From iOS 27 an app only gets a connected display if it asks like this; before that iOS hands it over by itself.
struct WantsBigScreen: UIViewControllerRepresentable {
    final class Asker: UIViewController {
        private var stop: (() -> Void)?
        override func viewDidLoad() {
            super.viewDidLoad(); view.isUserInteractionEnabled = false; guard #available(iOS 27.0, *) else { return }
            let c = UISceneConfiguration(name: "Big Screen", sessionRole: .windowExternalDisplayNonInteractive); c.delegateClass = BigScreenDelegate.self; let r = registerSceneAccessory(.externalNonInteractive(sceneConfiguration: c)); r.isEnabled = true
            stop = { [weak self] in self?.unregisterSceneAccessory(r) }
        }
        func giveBack() { stop?(); stop = nil }
    }
    func makeUIViewController(context: Context) -> Asker { Asker() }
    func updateUIViewController(_ c: Asker, context: Context) {}
    static func dismantleUIViewController(_ c: Asker, coordinator: ()) { c.giveBack() }
}

extension View {
    /// Text big enough to read from the sofa: laid out as if the TV were phone sized, then blown up.
    func sofaSized() -> some View { GeometryReader { box in let k = max(box.size.width / 900, 1); self.frame(width: box.size.width / k, height: box.size.height / k).scaleEffect(k, anchor: .topLeading) } }
}

/// What the phone shows while the picture is on the big screen. `picture` is what goes over there, score and all.
struct OnBigScreen<Picture: View>: View {
    @ViewBuilder let picture: Picture
    var body: some View {
        LinearGradient(colors: [Color(red: 0.07, green: 0.10, blue: 0.20), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            .onAppear { BigScreen.shared.show(ZStack { Color.black; picture }.ignoresSafeArea().environment(\.colorScheme, .dark)) }.onDisappear { BigScreen.shared.clear() }
    }
}
#endif

/// How to get the game onto a TV. Only the system can start the connection, so this says where to tap.
struct TVHelp: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                #if os(iOS)
                Section("Over AirPlay") { step(1, "Put the phone and the TV on the same Wi-Fi."); step(2, "Swipe down from the top right corner and tap Screen Mirroring."); step(3, "Pick your TV, then come back and start a game.") }
                Section("With a cable") { Text("Plug a TV or display glasses into the phone's USB-C port.") }
                Section { Text("The game fills the big screen and the phone becomes the controls. When you play in your room, the TV shows what the phone sees.") }
                #else
                Section { step(1, "Put the Mac and the TV on the same Wi-Fi."); step(2, "Click Control Center in the menu bar, then Screen Mirroring."); step(3, "Pick your TV and make this window full screen.") }
                #endif
            }
            .formStyle(.grouped).navigationTitle("Show on TV").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width: 460, height: 300)
        #endif
    }
    private func step(_ n: Int, _ s: String) -> some View { Label { Text(s) } icon: { Image(systemName: "\(n).circle.fill") } }
}
