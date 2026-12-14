// Zabehaty AI chat SDK: the entry point for iOS host apps.
//
//   ZabehatyAI.shared.start()                               // once, at launch
//   ZabehatyAI.shared.open(from: viewController, token: t)  // show the chat
//   ZabehatyAI.shared.setToken(t)                           // when the token refreshes
//   ZabehatyAI.shared.logout()                              // when the user logs out
//
// Copied into the Swift package by AI_Bot_App/tool/build_sdk.sh.

import Flutter
import FlutterPluginRegistrant
import UIKit

public final class ZabehatyAI {
    public static let shared = ZabehatyAI()

    /// The Flutter engine that runs the chat. One engine, started once and reused.
    public let engine = FlutterEngine(name: "zabehaty_ai")

    private lazy var channel = FlutterMethodChannel(
        name: "com.zabehaty.ai/auth", binaryMessenger: engine.binaryMessenger)
    private var started = false

    private init() {}

    /// Starts the engine. Call once, e.g. in `application(_:didFinishLaunchingWithOptions:)`,
    /// so the chat opens without a delay. `open` starts it too if you didn't.
    public func start() {
        guard !started else { return }
        started = true
        engine.run()
        GeneratedPluginRegistrant.register(with: engine)
    }

    /// Passes the user's access token to the chat. Call again whenever it refreshes.
    public func setToken(_ token: String) {
        start()
        channel.invokeMethod("setBearerToken", arguments: token)
    }

    /// Clears the token. Call when the user logs out.
    public func logout() {
        guard started else { return }
        channel.invokeMethod("clearBearerToken", arguments: nil)
    }

    /// Shows the chat full screen. It is pushed onto the presenter's navigation controller when
    /// there is one (the chat's back button pops it), otherwise presented modally (back dismisses it).
    /// Show one chat at a time: the engine drives a single screen.
    public func open(from presenter: UIViewController, token: String) {
        setToken(token)
        let chat = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
        chat.modalPresentationStyle = .fullScreen
        if let nav = presenter.navigationController {
            nav.pushViewController(chat, animated: true)
        } else {
            presenter.present(chat, animated: true)
        }
    }
}
