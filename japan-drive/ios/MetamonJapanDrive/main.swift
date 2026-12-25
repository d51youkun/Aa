import UIKit
import SceneKit
import GameController
import QuartzCore

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = GameViewController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        .landscape
    }
}

// MARK: - Touch button (hold-aware)

final class HoldButton: UIButton {
    var isHeldDown = false
    var onTap: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.black.withAlphaComponent(0.38)
        layer.cornerRadius = 16
        layer.borderWidth = 1.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.55).cgColor
        titleLabel?.font = .boldSystemFont(ofSize: 17)
        setTitleColor(.white, for: .normal)
        isMultipleTouchEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        isHeldDown = true
        backgroundColor = UIColor.white.withAlphaComponent(0.45)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let wasHeld = isHeldDown
        release()
        if wasHeld, let t = touches.first, bounds.contains(t.location(in: self)) {
            onTap?()
        }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { release() }
    func release() {
        isHeldDown = false
        backgroundColor = UIColor.black.withAlphaComponent(0.38)
    }
}

// MARK: - Minimap (whole Japan / regional / close)

final class MinimapView: UIView {
    var playerX: Float = 0
    var playerZ: Float = 0
    var heading: Float = 0
    var zoomMode = 0   // 0 whole Japan, 1 regional, 2 close

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.05, green: 0.16, blue: 0.28, alpha: 0.82)
        layer.cornerRadius = 14
        layer.borderWidth = 1.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.6).cgColor
        clipsToBounds = true
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        // world -> map transform
        let scale: CGFloat
        let centerX: CGFloat, centerZ: CGFloat
        switch zoomMode {
        case 1:
            scale = rect.width / 1500
            centerX = CGFloat(playerX); centerZ = CGFloat(playerZ)
        case 2:
            scale = rect.width / 620
            centerX = CGFloat(playerX); centerZ = CGFloat(playerZ)
        default:
            scale = min(rect.width / 3600, rect.height / 4600)
            centerX = -60; centerZ = 160
        }
        func map(_ x: Float, _ z: Float) -> CGPoint {
            CGPoint(x: rect.midX + (CGFloat(x) - centerX) * scale,
                    y: rect.midY + (CGFloat(z) - centerZ) * scale)
        }
        // land
        ctx.setFillColor(UIColor(red: 0.35, green: 0.65, blue: 0.38, alpha: 1).cgColor)
        ctx.setStrokeColor(UIColor(red: 0.85, green: 0.78, blue: 0.55, alpha: 1).cgColor)
        ctx.setLineWidth(1)
        for poly in LAND {
            ctx.beginPath()
            for (i, pt) in poly.enumerated() {
                let p = map(pt.x, pt.z)
                if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
            }
            ctx.closePath()
            ctx.drawPath(using: .fillStroke)
        }
        // highways
        ctx.setStrokeColor(UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 0.9).cgColor)
        ctx.setLineWidth(zoomMode == 0 ? 1.2 : 2)
        for (aName, bName) in ROUTES {
            let a = CITIES[cityIndex(aName)], b = CITIES[cityIndex(bName)]
            ctx.beginPath()
            ctx.move(to: map(a.x, a.z))
            ctx.addLine(to: map(b.x, b.z))
            ctx.strokePath()
        }
        // cities
        let labelFont = UIFont.boldSystemFont(ofSize: zoomMode == 0 ? 8 : 10)
        for city in CITIES {
            let p = map(city.x, city.z)
            if p.x < -20 || p.x > rect.width + 20 || p.y < -20 || p.y > rect.height + 20 { continue }
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 2.2, y: p.y - 2.2, width: 4.4, height: 4.4))
            if zoomMode > 0 || ["東京", "大阪", "札幌", "福岡", "名古屋", "仙台", "那覇"].contains(city.name) {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: labelFont,
                    .foregroundColor: UIColor.white,
                ]
                (city.name as NSString).draw(at: CGPoint(x: p.x + 4, y: p.y - 6), withAttributes: attrs)
            }
        }
        // player arrow
        let pp = map(playerX, playerZ)
        ctx.saveGState()
        ctx.translateBy(x: pp.x, y: pp.y)
        ctx.rotate(by: CGFloat(heading))
        ctx.setFillColor(UIColor(red: 1, green: 0.3, blue: 0.25, alpha: 1).cgColor)
        ctx.setStrokeColor(UIColor.white.cgColor)
        ctx.setLineWidth(1.4)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 0, y: -9))
        ctx.addLine(to: CGPoint(x: 6, y: 7))
        ctx.addLine(to: CGPoint(x: 0, y: 3.5))
        ctx.addLine(to: CGPoint(x: -6, y: 7))
        ctx.closePath()
        ctx.drawPath(using: .fillStroke)
        ctx.restoreGState()
        // north
        let nAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 11),
            .foregroundColor: UIColor.white,
        ]
        ("N↑" as NSString).draw(at: CGPoint(x: rect.width - 30, y: 5), withAttributes: nAttrs)
    }
}

// MARK: - Game

final class GameViewController: UIViewController, SCNSceneRendererDelegate {
    private var scnView: SCNView!
    private var scene: SCNScene!
    private var world: WorldData!
    private var clouds: SCNNode!
    private var carNode: SCNNode!
    private var wheelFL: SCNNode!, wheelFR: SCNNode!
    private var wheelSpin: [SCNNode] = []
    private var flameL: SCNNode!, flameR: SCNNode!
    private var cameraNode: SCNNode!
    private var traffic: [TrafficCar] = []
    private var peds: [Pedestrian] = []

    // player state
    private var started = true
    private var menuVisible = true
    private var px: Float = 0, pz: Float = 0, py: Float = 2.3
    private var vx: Float = 0, vz: Float = 0
    private var heading: Float = 0
    private var steerVis: Float = 0
    private var wheelAngle: Float = 0
    private var boostMeter: Float = 1
    private var boosting = false
    private var drifting = false
    private var cameraMode = 0
    private var camYawOff: Float = 0
    private var camPitchOff: Float = 0
    private var camPos = SCNVector3(0, 30, 60)
    private var shake: Float = 0
    private var menuAngle: Float = 0

    private var lastTime: TimeInterval = 0
    private var fpsEMA: Float = 120
    private var hudAccum: Float = 0
    private var adaptAccum: Float = 0
    private var maxContentScale: CGFloat = 2
    private var currentCity = ""
    private var bannerUntil: TimeInterval = 0
    private var hintUntil: TimeInterval = 0

    // input
    private var padPrev: [String: Bool] = [:]
    private var controllerName = ""

    // HUD
    private var placeLabel: UILabel!
    private var fpsLabel: UILabel!
    private var padLabel: UILabel!
    private var speedLabel: UILabel!
    private var gearLabel: UILabel!
    private var bannerLabel: UILabel!
    private var hintLabel: UILabel!
    private var debugLabel: UILabel!
    private var boostBarBg: UIView!
    private var boostBar: UIView!
    private var minimap: MinimapView!
    private var menuView: UIView!
    private var btnLeft: HoldButton!, btnRight: HoldButton!
    private var btnGas: HoldButton!, btnBrake: HoldButton!
    private var btnBoost: HoldButton!, btnDrift: HoldButton!
    private var btnView: HoldButton!, btnReset: HoldButton!, btnMap: HoldButton!

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    private var startX: Float { CITIES[cityIndex("東京")].x - 20 }
    private var startZ: Float { CITIES[cityIndex("東京")].z }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.45, green: 0.72, blue: 0.94, alpha: 1)
        view.isMultipleTouchEnabled = true
        buildScene()
        buildHUD()
        resetToTokyoStation()
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(controllerChanged),
            name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(controllerChanged),
            name: .GCControllerDidDisconnect, object: nil)
    }

    @objc private func controllerChanged() { /* label refreshed in HUD tick */ }

    private func buildScene() {
        scnView = SCNView(frame: view.bounds)
        scnView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scnView.preferredFramesPerSecond = 120
        scnView.rendersContinuously = true
        scnView.antialiasingMode = .multisampling4X
        scnView.isPlaying = true
        maxContentScale = scnView.contentScaleFactor
        view.addSubview(scnView)

        scene = SCNScene()
        scene.background.contents = UIColor(red: 0.45, green: 0.72, blue: 0.94, alpha: 1)
        scene.fogColor = UIColor(red: 0.62, green: 0.80, blue: 0.94, alpha: 1)
        scene.fogStartDistance = 520
        scene.fogEndDistance = 1750
        scene.fogDensityExponent = 1.0

        let builder = WorldBuilder()
        let worldNode = builder.build()
        world = builder.data
        scene.rootNode.addChildNode(worldNode)

        clouds = buildClouds()
        scene.rootNode.addChildNode(clouds)

        // lights
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1050
        sun.light?.color = UIColor(red: 1, green: 0.97, blue: 0.9, alpha: 1)
        sun.eulerAngles = SCNVector3(-Float.pi / 3.2, Float.pi / 5, 0)
        scene.rootNode.addChildNode(sun)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 520
        ambient.light?.color = UIColor(red: 0.85, green: 0.92, blue: 1, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        // city name labels (billboarded)
        for city in CITIES {
            let text = SCNText(string: city.name, extrusionDepth: 1.2)
            text.font = UIFont.boldSystemFont(ofSize: 22)
            text.flatness = 0.25
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.white
            mat.emission.contents = UIColor.white.withAlphaComponent(0.55)
            mat.lightingModel = .constant
            text.materials = [mat]
            let node = SCNNode(geometry: text)
            let (minB, maxB) = text.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((minB.x + maxB.x) / 2,
                                                   (minB.y + maxB.y) / 2, 0)
            node.scale = SCNVector3(0.62, 0.62, 0.62)
            node.position = SCNVector3(city.x, 78 + city.maxH * 0.55, city.z)
            let billboard = SCNBillboardConstraint()
            billboard.freeAxes = .Y
            node.constraints = [billboard]
            scene.rootNode.addChildNode(node)
        }

        traffic = makeTraffic(roads: world.roads, count: 36)
        for car in traffic { scene.rootNode.addChildNode(car.node) }
        peds = makePedestrians()
        for ped in peds { scene.rootNode.addChildNode(ped.node) }

        // player car (purple sports car)
        carNode = SCNNode(geometry: carGeometry(body: Col(hex: 0x7A3ED6),
                                                accent: Col(hex: 0xFFD94D),
                                                sporty: true, wheels: false))
        carNode.addChildNode(blobShadow(radius: 1.7))
        let wheelGeo = wheelGeometry()
        func makeWheel(_ x: Float, _ z: Float) -> (holder: SCNNode, spin: SCNNode) {
            let holder = SCNNode()
            holder.position = SCNVector3(x, 0.45, z)
            let spin = SCNNode(geometry: wheelGeo)
            holder.addChildNode(spin)
            carNode.addChildNode(holder)
            return (holder, spin)
        }
        let fl = makeWheel(-0.95, -1.55)
        let fr = makeWheel(0.95, -1.55)
        let rl = makeWheel(-0.95, 1.55)
        let rr = makeWheel(0.95, 1.55)
        wheelFL = fl.holder; wheelFR = fr.holder
        wheelSpin = [fl.spin, fr.spin, rl.spin, rr.spin]
        // boost flames
        func makeFlame(_ x: Float) -> SCNNode {
            let cone = SCNCone(topRadius: 0.02, bottomRadius: 0.3, height: 2.4)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 1, green: 0.55, blue: 0.15, alpha: 0.9)
            mat.emission.contents = UIColor(red: 1, green: 0.45, blue: 0.1, alpha: 1)
            mat.lightingModel = .constant
            cone.materials = [mat]
            let node = SCNNode(geometry: cone)
            node.position = SCNVector3(x, 0.45, 3.4)
            node.eulerAngles.x = Float.pi / 2
            node.isHidden = true
            carNode.addChildNode(node)
            return node
        }
        flameL = makeFlame(-0.55)
        flameR = makeFlame(0.55)
        scene.rootNode.addChildNode(carNode)

        cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.4
        cameraNode.camera?.zFar = 6500
        cameraNode.camera?.fieldOfView = 64
        scene.rootNode.addChildNode(cameraNode)

        scnView.scene = scene
        scnView.pointOfView = cameraNode
        scnView.delegate = self
    }

    private func hudLabel(size: CGFloat, bold: Bool = true) -> UILabel {
        let label = UILabel()
        label.font = bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
        label.textColor = .white
        label.shadowColor = UIColor.black.withAlphaComponent(0.65)
        label.shadowOffset = CGSize(width: 1.5, height: 1.5)
        label.numberOfLines = 0
        return label
    }

    private func buildHUD() {
        placeLabel = hudLabel(size: 21)
        view.addSubview(placeLabel)
        fpsLabel = hudLabel(size: 17)
        fpsLabel.textAlignment = .right
        view.addSubview(fpsLabel)
        padLabel = hudLabel(size: 15)
        padLabel.textAlignment = .right
        view.addSubview(padLabel)
        speedLabel = hudLabel(size: 54)
        speedLabel.textAlignment = .right
        view.addSubview(speedLabel)
        gearLabel = hudLabel(size: 18)
        gearLabel.textAlignment = .right
        view.addSubview(gearLabel)
        bannerLabel = hudLabel(size: 46)
        bannerLabel.textAlignment = .center
        bannerLabel.alpha = 0
        view.addSubview(bannerLabel)
        hintLabel = hudLabel(size: 15)
        hintLabel.textAlignment = .center
        view.addSubview(hintLabel)
        debugLabel = hudLabel(size: 12)
        debugLabel.textAlignment = .center
        debugLabel.alpha = 0.85
        view.addSubview(debugLabel)
        boostBarBg = UIView()
        boostBarBg.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        boostBarBg.layer.cornerRadius = 6
        view.addSubview(boostBarBg)
        boostBar = UIView()
        boostBar.backgroundColor = UIColor(red: 1, green: 0.62, blue: 0.1, alpha: 1)
        boostBar.layer.cornerRadius = 6
        view.addSubview(boostBar)
        minimap = MinimapView(frame: .zero)
        view.addSubview(minimap)

        btnLeft = HoldButton(); btnLeft.setTitle("◀", for: .normal)
        btnRight = HoldButton(); btnRight.setTitle("▶", for: .normal)
        btnGas = HoldButton(); btnGas.setTitle("アクセル", for: .normal)
        btnBrake = HoldButton(); btnBrake.setTitle("ブレーキ", for: .normal)
        btnBoost = HoldButton(); btnBoost.setTitle("ブースト", for: .normal)
        btnDrift = HoldButton(); btnDrift.setTitle("ドリフト", for: .normal)
        btnView = HoldButton(); btnView.setTitle("視点", for: .normal)
        btnReset = HoldButton(); btnReset.setTitle("東京駅へ", for: .normal)
        btnMap = HoldButton(); btnMap.setTitle("地図", for: .normal)
        for b in [btnLeft, btnRight, btnGas, btnBrake, btnBoost, btnDrift,
                  btnView, btnReset, btnMap] {
            view.addSubview(b!)
        }
        btnView.onTap = { [weak self] in self?.tapView() }
        btnReset.onTap = { [weak self] in self?.tapReset() }
        btnMap.onTap = { [weak self] in self?.tapMap() }

        // title / start menu
        menuView = UIView()
        menuView.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        view.addSubview(menuView)
        let title = hudLabel(size: 44)
        title.text = "メタモン・ジャパンドライブ"
        title.textAlignment = .center
        title.tag = 101
        menuView.addSubview(title)
        let sub = hudLabel(size: 19, bold: false)
        sub.text = "東京駅前からスタートして、日本全国を車で走ろう！\n北海道〜九州・沖縄まで、高速道路と橋でつながっているよ。"
        sub.textAlignment = .center
        sub.tag = 102
        menuView.addSubview(sub)
        let controls = hudLabel(size: 16, bold: false)
        controls.text = "ジョイコン: 左スティック=ハンドル / ZR=アクセル / ZL=ブレーキ・後退\nB=ドリフト・ブレーキ / A=ブースト・アクセル / Y=視点 / X=路上復帰 / 右スティック=カメラ / 十字キー=地図拡縮\nタッチでも操作できるよ"
        controls.textAlignment = .center
        controls.tag = 103
        menuView.addSubview(controls)
        let startBtn = UIButton(type: .system)
        startBtn.setTitle("▶ 東京駅からスタート", for: .normal)
        startBtn.titleLabel?.font = .boldSystemFont(ofSize: 26)
        startBtn.setTitleColor(.white, for: .normal)
        startBtn.backgroundColor = UIColor(red: 0.85, green: 0.25, blue: 0.2, alpha: 0.95)
        startBtn.layer.cornerRadius = 18
        startBtn.tag = 104
        startBtn.addTarget(self, action: #selector(tapStart), for: .touchUpInside)
        menuView.addSubview(startBtn)
        for b in [btnLeft, btnRight, btnGas, btnBrake, btnBoost, btnDrift,
                  btnView, btnReset, btnMap] {
            if let b = b { view.bringSubviewToFront(b) }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        let safe = view.safeAreaInsets
        placeLabel.frame = CGRect(x: safe.left + 16, y: safe.top + 8, width: 420, height: 58)
        fpsLabel.frame = CGRect(x: b.width - safe.right - 216, y: safe.top + 8, width: 200, height: 26)
        padLabel.frame = CGRect(x: b.width - safe.right - 316, y: safe.top + 34, width: 300, height: 24)
        let mapSize = min(b.height * 0.42, 300)
        minimap.frame = CGRect(x: safe.left + 14, y: safe.top + 66, width: mapSize * 0.82, height: mapSize)
        bannerLabel.frame = CGRect(x: b.width * 0.2, y: b.height * 0.16, width: b.width * 0.6, height: 64)
        hintLabel.frame = CGRect(x: b.width * 0.18, y: b.height - safe.bottom - 40,
                                 width: b.width * 0.64, height: 30)
        speedLabel.frame = CGRect(x: b.width - safe.right - 236, y: b.height - safe.bottom - 292,
                                  width: 220, height: 66)
        gearLabel.frame = CGRect(x: b.width - safe.right - 236, y: b.height - safe.bottom - 232,
                                 width: 220, height: 26)
        boostBarBg.frame = CGRect(x: b.width - safe.right - 226, y: b.height - safe.bottom - 202,
                                  width: 210, height: 13)
        debugLabel.frame = CGRect(x: b.width * 0.24, y: b.height - safe.bottom - 66,
                                  width: b.width * 0.52, height: 20)
        // touch controls
        let by = b.height - safe.bottom - 92
        btnLeft.frame = CGRect(x: safe.left + 16, y: by, width: 84, height: 76)
        btnRight.frame = CGRect(x: safe.left + 112, y: by, width: 84, height: 76)
        btnDrift.frame = CGRect(x: safe.left + 208, y: by + 8, width: 92, height: 60)
        btnGas.frame = CGRect(x: b.width - safe.right - 118, y: by - 66, width: 102, height: 84)
        btnBrake.frame = CGRect(x: b.width - safe.right - 232, y: by - 40, width: 102, height: 70)
        btnBoost.frame = CGRect(x: b.width - safe.right - 232, y: by + 38, width: 102, height: 54)
        btnView.frame = CGRect(x: b.width - safe.right - 96, y: safe.top + 66, width: 80, height: 46)
        btnMap.frame = CGRect(x: b.width - safe.right - 96, y: safe.top + 120, width: 80, height: 46)
        btnReset.frame = CGRect(x: b.width - safe.right - 96, y: safe.top + 174, width: 80, height: 46)
        menuView.frame = CGRect(x: 0, y: 0, width: b.width, height: b.height * 0.60)
        if let title = menuView.viewWithTag(101) {
            title.frame = CGRect(x: 40, y: 18, width: b.width - 80, height: 60)
        }
        if let sub = menuView.viewWithTag(102) {
            sub.frame = CGRect(x: 40, y: 84, width: b.width - 80, height: 64)
        }
        if let controls = menuView.viewWithTag(103) {
            controls.frame = CGRect(x: 40, y: b.height * 0.60 - 92, width: b.width - 80, height: 84)
        }
        if let startBtn = menuView.viewWithTag(104) {
            startBtn.frame = CGRect(x: b.width / 2 - 190, y: b.height * 0.60 - 168, width: 380, height: 62)
        }
    }

    @objc private func tapStart() { startGame() }
    @objc private func tapView() { cameraMode = (cameraMode + 1) % 4 }
    @objc private func tapReset() { resetToTokyoStation() }
    @objc private func tapMap() { minimap.zoomMode = (minimap.zoomMode + 1) % 3 }

    private func startGame() {
        // The car is drivable from launch; this only dismisses the overlay.
        if !menuVisible { return }
        menuVisible = false
        started = true
        DispatchQueue.main.async { [weak self] in self?.menuView.isHidden = true }
        hintUntil = CACurrentMediaTime() + 9
        showBanner("東京駅")
    }

    private func resetToTokyoStation() {
        px = startX; pz = startZ
        vx = 0; vz = 0
        heading = 0   // facing north, station on the right
        py = 2.14   // avenue / city-pad height, never a highway deck
        vy = 0
        camYawOff = 0; camPitchOff = 0
        currentCity = "東京"
        snapCamera()
    }

    private func showBanner(_ text: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.bannerLabel.text = text
            self.bannerUntil = CACurrentMediaTime() + 2.6
            UIView.animate(withDuration: 0.35) { self.bannerLabel.alpha = 1 }
        }
    }

    // MARK: Input

    private struct Input {
        var steer: Float = 0
        var gas: Float = 0
        var brake: Float = 0
        var boost = false
        var drift = false
        var camX: Float = 0
        var camY: Float = 0
    }

    private func edge(_ key: String, _ pressed: Bool) -> Bool {
        let was = padPrev[key] ?? false
        padPrev[key] = pressed
        return pressed && !was
    }

    private var lastSteer: Float = 0
    private var lastGas: Float = 0
    private var lastBrake: Float = 0

    private func readInput() -> Input {
        var input = Input()
        if btnLeft.isHeldDown { input.steer -= 1 }
        if btnRight.isHeldDown { input.steer += 1 }
        if btnGas.isHeldDown { input.gas = 1 }
        if btnBrake.isHeldDown { input.brake = 1 }
        if btnBoost.isHeldDown { input.boost = true }
        if btnDrift.isHeldDown { input.drift = true }

        // Merge EVERY connected controller (Joy-Con pair, single Joy-Con
        // L/R, Pro Controller, ...). Extended and micro profiles both read.
        let controllers = GCController.controllers()
        controllerName = controllers.compactMap { $0.vendorName }.joined(separator: " + ")
        for controller in controllers {
            if let pad = controller.extendedGamepad {
                var sx = pad.leftThumbstick.xAxis.value
                if abs(sx) < 0.12 { sx = 0 }
                input.steer += sx
                // left stick up/down also drives (alternative throttle)
                let sy = pad.leftThumbstick.yAxis.value
                if sy > 0.25 { input.gas = max(input.gas, sy) }
                if sy < -0.25 { input.brake = max(input.brake, -sy) }
                input.gas = max(input.gas, pad.rightTrigger.value)
                input.brake = max(input.brake, pad.leftTrigger.value)
                // A = boost + throttle, B = drift + brake (both always useful)
                if pad.buttonA.isPressed { input.boost = true; input.gas = max(input.gas, 0.85) }
                if pad.buttonB.isPressed { input.drift = true; input.brake = max(input.brake, 0.85) }
                if pad.rightShoulder.isPressed { input.boost = true }
                if pad.leftShoulder.isPressed { input.drift = true }
                var rx = pad.rightThumbstick.xAxis.value
                var ry = pad.rightThumbstick.yAxis.value
                if abs(rx) < 0.15 { rx = 0 }
                if abs(ry) < 0.15 { ry = 0 }
                input.camX += rx
                input.camY += ry
                if edge("y", pad.buttonY.isPressed) { cameraMode = (cameraMode + 1) % 4 }
                if edge("x", pad.buttonX.isPressed) { returnToRoadOrTokyo() }
                if edge("dup", pad.dpad.up.isPressed) {
                    minimap.zoomMode = min(2, minimap.zoomMode + 1)
                }
                if edge("ddown", pad.dpad.down.isPressed) {
                    minimap.zoomMode = max(0, minimap.zoomMode - 1)
                }
                if edge("dleft", pad.dpad.left.isPressed) { tapMap() }
                if edge("dright", pad.dpad.right.isPressed) {
                    cameraMode = (cameraMode + 1) % 4
                }
                if edge("menu", pad.buttonMenu.isPressed) {
                    if menuVisible {
                        startGame()
                    } else {
                        menuVisible = true
                        DispatchQueue.main.async { [weak self] in self?.menuView.isHidden = false }
                    }
                }
            } else if let micro = controller.microGamepad {
                // Single Joy-Con / micro profile: stick steers and drives,
                // A = throttle, X = brake.
                var sx = micro.dpad.xAxis.value
                if abs(sx) < 0.15 { sx = 0 }
                input.steer += sx
                let sy = micro.dpad.yAxis.value
                if sy > 0.2 { input.gas = max(input.gas, sy) }
                if sy < -0.2 { input.brake = max(input.brake, -sy) }
                if micro.buttonA.isPressed { input.gas = 1 }
                if micro.buttonX.isPressed { input.brake = 1 }
                if edge("micromenu", micro.buttonMenu.isPressed) { returnToRoadOrTokyo() }
            }
        }
        input.steer = clampf(input.steer, -1, 1)
        input.camX = clampf(input.camX, -1, 1)
        input.camY = clampf(input.camY, -1, 1)
        lastSteer = input.steer
        lastGas = input.gas
        lastBrake = input.brake
        // Any driving input dismisses the title overlay and starts.
        if menuVisible && (abs(input.steer) > 0.15 || input.gas > 0.1 ||
                           input.brake > 0.1 || input.boost || input.drift) {
            startGame()
        }
        return input
    }

    private func returnToRoadOrTokyo() {
        let tokyo = CITIES[cityIndex("東京")]
        if dist2(px, pz, tokyo.x, tokyo.z) < 190 {
            resetToTokyoStation()
            return
        }
        var bestD: Float = 1e9
        var best: (x: Float, z: Float, y: Float, heading: Float)? = nil
        for road in world.roads {
            let s = road.samples
            for i in 0..<s.count {
                let d = dist2(px, pz, s[i].x, s[i].z)
                if d < bestD {
                    bestD = d
                    let n = s[min(i + 1, s.count - 1)]
                    best = (s[i].x, s[i].z, s[i].y, atan2(n.x - s[i].x, -(n.z - s[i].z)))
                }
            }
        }
        if let b = best {
            px = b.x; pz = b.z; py = b.y
            heading = b.heading
            vx = 0; vz = 0
            camYawOff = 0
            snapCamera()
        }
    }

    // MARK: Frame update

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastTime == 0 { lastTime = time }
        let rawDt = Float(time - lastTime)
        lastTime = time
        if rawDt > 0.0001 {
            fpsEMA = fpsEMA * 0.92 + (1 / rawDt) * 0.08
        }
        let dt = clampf(rawDt, 1.0 / 240.0, 1.0 / 30.0)
        let input = readInput()

        updateTraffic(dt: dt)
        updatePeds(dt: dt, time: time)
        clouds.position.x += dt * 3.2
        if clouds.position.x > 900 { clouds.position.x = -900 }

        if started {
            stepPhysics(dt: dt, input: input)
            updateCamera(dt: dt, input: input)
        } else {
            menuAngle += dt * 0.07
            let tokyo = CITIES[cityIndex("東京")]
            let cx = tokyo.x + 8, cz = tokyo.z
            cameraNode.position = SCNVector3(cx + sin(menuAngle) * 105, 36,
                                             cz + cos(menuAngle) * 105)
            cameraNode.look(at: SCNVector3(tokyo.x + 30, 12, tz0(tokyo)))
            placeCarNode()
        }

        hudAccum += dt
        if hudAccum > 0.12 {
            hudAccum = 0
            refreshHUD()
        }
        adaptAccum += dt
        if adaptAccum > 2.5 {
            adaptAccum = 0
            adaptResolution()
        }
    }

    private func tz0(_ city: City) -> Float { city.z }

    private func adaptResolution() {
        let current = scnView.contentScaleFactor
        var target = current
        if fpsEMA < 102 && current > maxContentScale * 0.55 {
            target = max(maxContentScale * 0.55, current - 0.25)
        } else if fpsEMA > 117 && current < maxContentScale {
            target = min(maxContentScale, current + 0.25)
        }
        if target != current {
            DispatchQueue.main.async { [weak self] in
                self?.scnView.contentScaleFactor = target
            }
        }
    }

    private var vy: Float = 0

    private func stepPhysics(dt: Float, input: Input) {
        let fwdX = sin(heading), fwdZ = -cos(heading)
        let rightX = cos(heading), rightZ = sin(heading)
        var vf = vx * fwdX + vz * fwdZ
        var vr = vx * rightX + vz * rightZ

        let surf = world.surface(x: px, z: pz, currentY: py)
        let inWater = !surf.onLand && !surf.onRoad
        let offRoad = surf.onLand && !surf.onRoad

        boosting = input.boost && boostMeter > 0.02 && vf > 4
        if boosting {
            boostMeter = max(0, boostMeter - dt * 0.30)
        } else {
            boostMeter = min(1, boostMeter + dt * (drifting ? 0.30 : 0.13))
        }
        drifting = input.drift && abs(vf) > 12

        // steering (less at high speed, more while drifting)
        let speedAbs = abs(vf)
        let turnRate: Float = (drifting ? 2.5 : 1.85) / (1 + speedAbs / 55)
        let steerAuthority = clampf(speedAbs / 9, 0, 1)
        if speedAbs > 0.6 {
            heading += input.steer * turnRate * steerAuthority * dt * (vf < 0 ? -1 : 1)
        }
        steerVis = lerpf(steerVis, input.steer * 0.5, clampf(dt * 10, 0, 1))

        // engine / brake / reverse
        let maxForward: Float = inWater ? 13 : (offRoad ? 36 : (boosting ? 94 : 68))
        if input.gas > 0.03 {
            let accel: Float = boosting ? 58 : 36
            if vf < maxForward { vf += accel * input.gas * dt }
        }
        if input.brake > 0.03 {
            if vf > 1.5 {
                vf -= 58 * input.brake * dt
            } else if vf > -23 {
                vf -= 26 * input.brake * dt   // reverse
            }
        }
        if input.drift && vf > 0 {
            vf -= 13 * dt
        }
        // slope gravity
        let ahead = world.surface(x: px + fwdX * 7, z: pz + fwdZ * 7, currentY: py).y
        let behind = world.surface(x: px - fwdX * 7, z: pz - fwdZ * 7, currentY: py).y
        vf -= ((ahead - behind) / 14) * 40 * dt
        // drag
        let drag: Float = inWater ? 1.5 : (offRoad ? 0.55 : 0.16)
        vf *= exp(-drag * dt)
        if input.gas < 0.03 && input.brake < 0.03 && abs(vf) < 0.7 { vf = 0 }
        vf = clampf(vf, -24, 98)

        // lateral grip (drift = slide)
        let grip: Float = drifting ? 2.1 : (inWater ? 2.6 : 9.5)
        vr *= exp(-grip * dt)

        let nfX = sin(heading), nfZ = -cos(heading)
        let nrX = cos(heading), nrZ = sin(heading)
        vx = nfX * vf + nrX * vr
        vz = nfZ * vf + nrZ * vr
        px += vx * dt
        pz += vz * dt
        px = clampf(px, -2450, 2450)
        pz = clampf(pz, -2650, 3050)

        resolveCollisions()
        // ground height with simple falling
        let ground = world.surface(x: px, z: pz, currentY: py).y
        if py > ground + 0.25 {
            vy -= 55 * dt
            py += vy * dt
            if py <= ground { py = ground; vy = 0 }
        } else {
            py = lerpf(py, ground, clampf(dt * 14, 0, 1))
            vy = 0
        }
        wheelAngle += (vf / 0.45) * dt
        placeCarNode()
        flameL.isHidden = !boosting
        flameR.isHidden = !boosting
        if boosting {
            let s = 0.85 + 0.3 * sin(Float(CACurrentMediaTime()) * 47)
            flameL.scale = SCNVector3(s, s, s)
            flameR.scale = SCNVector3(s, s, s)
        }
        shake = max(0, shake - dt * 2.4)
    }

    private func resolveCollisions() {
        let carR: Float = 1.55
        for idx in world.nearbyColliders(x: px, z: pz) {
            let c = world.colliders[idx]
            if dist2(px, pz, c.x, c.z) > max(c.hx, c.hz) + carR + 6 { continue }
            let dx = px - c.x, dz = pz - c.z
            let cs = cos(c.yaw), sn = sin(c.yaw)
            var lx = dx * cs - dz * sn
            var lz = dx * sn + dz * cs
            let ex = c.hx + carR, ez = c.hz + carR
            if abs(lx) >= ex || abs(lz) >= ez { continue }
            let penX = ex - abs(lx)
            let penZ = ez - abs(lz)
            if penX < penZ {
                lx = (lx < 0 ? -ex : ex)
            } else {
                lz = (lz < 0 ? -ez : ez)
            }
            px = c.x + lx * cs + lz * sn
            pz = c.z - lx * sn + lz * cs
            let speed = (vx * vx + vz * vz).squareRoot()
            vx *= 0.45; vz *= 0.45
            if speed > 14 { shake = min(1, speed / 70) }
        }
        for m in world.mountainCircles {
            let d = dist2(px, pz, m.x, m.z)
            if d < m.r && d > 0.01 {
                px = m.x + (px - m.x) / d * m.r
                pz = m.z + (pz - m.z) / d * m.r
                vx *= 0.5; vz *= 0.5
            }
        }
        for car in traffic {
            let cp = car.node.position
            let d = dist2(px, pz, cp.x, cp.z)
            if d < 4.3 && d > 0.01 && abs(py - cp.y) < 3 {
                px = cp.x + (px - cp.x) / d * 4.3
                pz = cp.z + (pz - cp.z) / d * 4.3
                vx *= 0.55; vz *= 0.55
                shake = max(shake, 0.45)
            }
        }
    }

    private func placeCarNode() {
        carNode.position = SCNVector3(px, py, pz)
        let driftLean = clampf((vx * cos(heading) + vz * sin(heading)) * 0.006, -0.09, 0.09)
        carNode.eulerAngles = SCNVector3(0, -heading, driftLean)
        wheelFL.eulerAngles.y = -steerVis
        wheelFR.eulerAngles.y = -steerVis
        for spin in wheelSpin { spin.eulerAngles.x = wheelAngle }
    }

    private func snapCamera() {
        let dist: Float = 17, height: Float = 7.5
        camPos = SCNVector3(px - sin(heading) * dist, py + height,
                            pz + cos(heading) * dist)
        cameraNode.position = camPos
        cameraNode.look(at: SCNVector3(px + sin(heading) * 9, py + 2.2,
                                       pz - cos(heading) * 9))
    }

    private func updateCamera(dt: Float, input: Input) {
        camYawOff += input.camX * dt * 2.3
        camPitchOff = clampf(camPitchOff + input.camY * dt * 14, -5, 22)
        if abs(input.camX) < 0.05 {
            camYawOff = angleLerp(camYawOff, 0, dt * 0.55)
        }
        let speed = (vx * vx + vz * vz).squareRoot()
        if cameraMode == 2 {
            // hood view
            let fx = sin(heading), fz = -cos(heading)
            cameraNode.position = SCNVector3(px + fx * 0.3, py + 1.62, pz + fz * 0.3)
            cameraNode.look(at: SCNVector3(px + fx * 30, py + 1.1, pz + fz * 30))
            camPos = cameraNode.position
        } else {
            var dist: Float = 17, height: Float = 7.5
            if cameraMode == 1 { dist = 10.5; height = 4.6 }
            if cameraMode == 3 { dist = 48; height = 40 }
            dist += speed * 0.055
            let yaw = heading + camYawOff
            let desired = SCNVector3(px - sin(yaw) * dist,
                                     py + height + camPitchOff,
                                     pz + cos(yaw) * dist)
            let k = clampf(1 - exp(-dt * 5.2), 0, 1)
            camPos = SCNVector3(lerpf(camPos.x, desired.x, k),
                                lerpf(camPos.y, desired.y, k),
                                lerpf(camPos.z, desired.z, k))
            var pos = camPos
            if shake > 0.01 {
                pos.x += Float.random(in: -1...1) * shake * 0.5
                pos.y += Float.random(in: -1...1) * shake * 0.4
            }
            // keep camera above ground/water
            let groundY = world.surface(x: pos.x, z: pos.z, currentY: pos.y).y
            pos.y = max(pos.y, groundY + 2.2)
            cameraNode.position = pos
            cameraNode.look(at: SCNVector3(px + sin(heading) * 8, py + 2.3,
                                           pz - cos(heading) * 8))
        }
        let targetFov: CGFloat = boosting ? 73 : 64
        if let cam = cameraNode.camera {
            cam.fieldOfView += (targetFov - cam.fieldOfView) * CGFloat(clampf(dt * 4, 0, 1))
        }
    }

    private func updateTraffic(dt: Float) {
        for car in traffic {
            let road = world.roads[car.roadIndex]
            car.dist += car.dir * car.speed * dt
            if car.dist > road.length - 6 {
                car.dist = road.length - 6
                car.dir = -1
            } else if car.dist < 6 {
                car.dist = 6
                car.dir = 1
            }
            let pose = roadPose(road, car.dist, dir: car.dir)
            car.node.position = SCNVector3(pose.x, pose.y, pose.z)
            car.node.eulerAngles.y = -pose.heading
            car.node.isHidden = dist2(px, pz, pose.x, pose.z) > 1050
        }
    }

    private func updatePeds(dt: Float, time: TimeInterval) {
        for ped in peds {
            if dist2(px, pz, ped.cx, ped.cz) > 700 {
                ped.node.isHidden = true
                continue
            }
            ped.node.isHidden = false
            ped.angle += ped.speed * dt
            let x = ped.cx + cos(ped.angle) * ped.radius
            let z = ped.cz + sin(ped.angle) * ped.radius
            let bob = abs(sin(Float(time) * 7 + ped.phase)) * 0.15
            ped.node.position = SCNVector3(x, 2.14 + bob, z)
            let sign: Float = ped.speed >= 0 ? 1 : -1
            let dx = -sin(ped.angle) * sign
            let dz = cos(ped.angle) * sign
            ped.node.eulerAngles.y = -atan2(dx, -dz)
        }
    }

    // MARK: HUD refresh (main thread)

    private func refreshHUD() {
        let speed = (vx * vx + vz * vz).squareRoot()
        let kmh = Int((speed * 2.56).rounded())
        let vf = vx * sin(heading) - vz * cos(heading)
        let gear = vf < -1 ? "R" : (speed < 0.8 ? "N" : "D")
        let fps = Int(fpsEMA.rounded())
        let padText = controllerName.isEmpty
            ? "ジョイコン未接続（タッチ操作）"
            : "🎮 \(controllerName) 接続中"
        // nearest city / place
        var nearest = CITIES[0]
        var nearestD: Float = 1e9
        for c in CITIES {
            let d = dist2(px, pz, c.x, c.z)
            if d < nearestD { nearestD = d; nearest = c }
        }
        let surf = world.surface(x: px, z: pz, currentY: py)
        let placeText: String
        if nearestD < nearest.radius * 1.18 {
            placeText = "📍 \(nearest.name)"
            if started && currentCity != nearest.name {
                currentCity = nearest.name
                showBanner(nearest.name)
            }
        } else if surf.onLand || surf.onRoad {
            placeText = "📍 \(nearest.name)まで約\(Int(nearestD * 0.71))km"
        } else {
            placeText = "📍 海上（\(nearest.name)沖）"
        }
        let now = CACurrentMediaTime()
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.placeLabel.text = placeText
            self.fpsLabel.text = "\(fps) FPS"
            self.fpsLabel.textColor = fps >= 100
                ? UIColor(red: 0.55, green: 1, blue: 0.6, alpha: 1)
                : UIColor(red: 1, green: 0.85, blue: 0.4, alpha: 1)
            self.padLabel.text = padText
            self.debugLabel.text = String(
                format: "入力 steer %.2f  gas %.2f  brake %.2f  pad:%@",
                self.lastSteer, self.lastGas, self.lastBrake,
                self.controllerName.isEmpty ? "なし" : self.controllerName)
            self.speedLabel.text = "\(kmh) km/h"
            self.gearLabel.text = "ギア \(gear)" + (self.drifting ? "　ドリフト中！" : "")
            let bg = self.boostBarBg.frame
            self.boostBar.frame = CGRect(x: bg.minX + 2, y: bg.minY + 2,
                                         width: (bg.width - 4) * CGFloat(self.boostMeter),
                                         height: bg.height - 4)
            self.minimap.playerX = self.px
            self.minimap.playerZ = self.pz
            self.minimap.heading = self.heading
            self.minimap.setNeedsDisplay()
            if now > self.bannerUntil && self.bannerLabel.alpha > 0 {
                UIView.animate(withDuration: 0.5) { self.bannerLabel.alpha = 0 }
            }
            if self.started && now < self.hintUntil {
                self.hintLabel.text = "ZR/A アクセル / ZL/B ブレーキ / 左スティック上下でも走れる / Y 視点 / X 路上復帰"
                self.hintLabel.alpha = 1
            } else {
                self.hintLabel.alpha = 0
            }
            let touchAlpha: CGFloat = self.controllerName.isEmpty ? 1 : 0.38
            for b in [self.btnLeft, self.btnRight, self.btnGas, self.btnBrake,
                      self.btnBoost, self.btnDrift] {
                b?.alpha = touchAlpha
            }
        }
    }
}
