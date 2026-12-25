// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Metal

/// 全コア共通の抽象化。各機種のコア（libretro / Dolphin / Azahar 等）は
/// このプロトコルに適合するアダプタとして組み込む。
/// UI・ライブラリ・JIT層はコア実装の詳細を知らない。
protocol EmulatorCore: AnyObject {
    var console: Console { get }
    /// 表示名（例: "mGBA", "Dolphin (iCube)"）。ライセンス表記画面にも使う。
    var coreName: String { get }
    var coreVersion: String { get }
    var licenseName: String { get }

    /// JIT が有効な場合に使う実行モードか。JITなしではインタプリタ等に落とす。
    var usesJITWhenAvailable: Bool { get }

    func loadGame(at url: URL) throws
    func start()
    func pause()
    func resume()
    func stop()
    func reset()

    /// 倍速。対応速度はコアごとに異なる（例: [1, 2, 3, 4]）。
    var supportedSpeeds: [Double] { get }
    func setSpeed(multiplier: Double)

    /// バッテリーセーブの保存先。インポートしたセーブはここへ配置される。
    var saveDataURL: URL? { get }
    /// ステートセーブ／ロード。
    func saveState(to url: URL) throws
    func loadState(from url: URL) throws

    /// チート適用（ユーザー入力コード）。対応しないコアは空実装でよい。
    func applyCheats(_ cheats: [CheatCode])
    /// 巻き戻し対応か。
    var supportsRewind: Bool { get }
    func rewind(seconds: Double)
    /// 現在フレームのスクリーンショット（PNGデータ）。
    func screenshotPNG() -> Data?
    /// 内部解像度の倍率（対応コアのみ）。
    func setInternalResolution(scale: Int)
    /// ディスク入替（GC複数枚等、対応コアのみ）。
    func swapDisc(to url: URL) throws

    /// 入力。ボタンは機種非依存の抽象ボタンで渡す。
    func setButton(_ button: EmuButton, player: Int, pressed: Bool)
    func setAnalogStick(player: Int, x: Float, y: Float)
    func setTouch(x: Float, y: Float, pressed: Bool)
}

/// 機種非依存の抽象ボタン。各コアアダプタが実機ボタンへ写像する。
enum EmuButton: String, CaseIterable {
    case up, down, left, right
    case a, b, x, y
    case l, r, zl, zr
    case start, select
    case cUp, cDown, cLeft, cRight
}

/// コア登録表。実装済みコアはここへ登録する。
/// 未実装機種は nil を返し、UI は「準備中」と表示する。
enum CoreRegistry {
    static func makeCore(for console: Console) -> EmulatorCore? {
        // TODO: 段階実装（docs/roadmap 参照）
        //  1. GB/GBA/FC/SFC（libretro系）
        //  2. N64 / DS
        //  3. GC/Wii（Dolphin / iCube）
        //  4. 3DS（Azahar）
        _ = console
        return nil
    }

    static func isImplemented(_ console: Console) -> Bool {
        makeCore(for: console) != nil
    }
}
