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

    func show(_ view: UIView) {
        guard let scene else { return }; let w = UIWindow(windowScene: scene), c = UIViewController(); c.view = view; w.rootViewController = c; w.isHidden = false; window = w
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

/// What the phone shows while the picture is on the big screen.
struct OnBigScreen: View {
    let make: () -> UIView
    var body: some View {
        LinearGradient(colors: [Color(red: 0.07, green: 0.10, blue: 0.20), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            .onAppear { BigScreen.shared.show(make()) }.onDisappear { BigScreen.shared.clear() }
    }
}
#endif
