import UIKit
import WebKit
import GameController

// MetamonFPS iOS: WKWebView shell + Joy-Con / gamepad bridge (GameController).
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = GameViewController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return .landscape
    }
}

final class GameViewController: UIViewController {
    private var webView: WKWebView!
    private var padTimer: Timer?

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.47, green: 0.78, blue: 0.95, alpha: 1)

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        view.addSubview(webView)

        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }

        // Joy-Con / gamepad: start discovery and poll at ~60 Hz.
        NotificationCenter.default.addObserver(
            self, selector: #selector(controllerConnected),
            name: .GCControllerDidConnect, object: nil)
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        padTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.pushPadState()
        }
    }

    @objc private func controllerConnected() {
        pushPadState()
    }

    private func pushPadState() {
        guard let webView = webView else { return }
        // Prefer an extended gamepad (Joy-Con pair / Pro Controller / DualSense...).
        let controller = GCController.controllers().first { $0.extendedGamepad != nil }
            ?? GCController.controllers().first
        guard let pad = controller?.extendedGamepad else {
            webView.evaluateJavaScript("window.__padState=null;", completionHandler: nil)
            return
        }
        let lx = pad.leftThumbstick.xAxis.value
        let ly = -pad.leftThumbstick.yAxis.value
        let rx = pad.rightThumbstick.xAxis.value
        let ry = -pad.rightThumbstick.yAxis.value
        // Button indices match the web Gamepad API mapping used by the game:
        // 0 jump, 1 build, 2 pickup/reload, 3 weapon, 4 L piece, 5 R place,
        // 6 ZL aim, 7 ZR fire, 12 dpad-up heal, 13 dpad-down view.
        var buttons = [Int](repeating: 0, count: 16)
        buttons[0] = pad.buttonB.isPressed ? 1 : 0 // B (bottom): jump
        buttons[1] = pad.buttonA.isPressed ? 1 : 0 // A (right): build toggle
        buttons[2] = pad.buttonX.isPressed ? 1 : 0
        buttons[3] = pad.buttonY.isPressed ? 1 : 0
        buttons[4] = pad.leftShoulder.isPressed ? 1 : 0
        buttons[5] = pad.rightShoulder.isPressed ? 1 : 0
        buttons[6] = pad.leftTrigger.isPressed ? 1 : 0
        buttons[7] = pad.rightTrigger.isPressed ? 1 : 0
        buttons[12] = pad.dpad.up.isPressed ? 1 : 0
        buttons[13] = pad.dpad.down.isPressed ? 1 : 0
        let name = controller?.vendorName ?? "Gamepad"
        let nameJSON = (try? JSONSerialization.data(withJSONObject: [name]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[\"Gamepad\"]"
        let nameLiteral = String(nameJSON.dropFirst().dropLast())
        let js = "window.__padState={axes:[\(lx),\(ly),\(rx),\(ry)],"
            + "buttons:[\(buttons.map(String.init).joined(separator: ","))],"
            + "name:\(nameLiteral)};"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }
}
