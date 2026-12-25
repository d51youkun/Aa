// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import UIKit

/// JIT 有効化の導線をまとめる層。3経路に対応する。
///  1. 内蔵 JIT（Built-in StikJIT 方式: ヘルパー拡張＋RemotePairing、ペアリングファイル必須）
///  2. 外部 StikDebug からのアタッチ
///  3. AppNext 内で JIT 有効化して起動された場合（明示 JIT ON/OFF を尊重する）
/// どの経路でも、最終判定は JITProbe の実メモリプローブで行う。
/// JIT が無くても軽い機種はインタプリタで動く。
@MainActor
final class JITManager: ObservableObject {
    enum State: Equatable {
        case unknown
        case available          // プローブ成功。JIT 使用可
        case unavailable        // プローブ失敗。インタプリタで動作
    }

    @Published private(set) var state: State = .unknown
    @Published private(set) var debuggerAttached: Bool = false
    @Published var lastMessage: String?

    var isJITAvailable: Bool { state == .available }

    var stateLabel: String {
        switch state {
        case .unknown: return "未確認"
        case .available: return "JIT有効"
        case .unavailable: return "JITなし（インタプリタ）"
        }
    }

    func refreshProbe() {
        debuggerAttached = JITProbe.isDebuggerAttached
        state = JITProbe.probe() ? .available : .unavailable
    }

    /// 内蔵 JIT の有効化。ヘルパー拡張が同梱されたビルドでのみ実処理が入る。
    /// 骨組み段階では未実装を正直に表示する。
    func enableBuiltInJIT() {
        // TODO: ヘルパー拡張（RemotePairing トンネル越しに自プロセスへ
        // debugserver アタッチ）＋ペアリングファイル取り込みを実装する。
        // AppNext ゲストとして動く場合は拡張を作れないため、その場合は
        // AppNext 側の JIT 有効化か外部 StikDebug を案内する。
        lastMessage = "内蔵JITは準備中です。いまはStikDebugかAppNextのJIT有効化を使ってください。"
        refreshProbe()
    }

    /// 外部 StikDebug で JIT を有効化する。
    /// iCube 実績方式: stikdebug://enable-jit?bundle-id=<id>&pid=<pid>&script-name=universal.js
    /// pid が無いと起動経路に入って失敗する。TXM 環境では universal.js 指定が必須。
    /// URL を開けたこと自体は成功ではない。復帰後に CS_DEBUGGED をポーリング検証する。
    func openStikDebug() {
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let pid = ProcessInfo.processInfo.processIdentifier
        let urlString = "stikdebug://enable-jit?bundle-id=\(bundleID)&pid=\(pid)&script-name=universal.js"
        guard let url = URL(string: urlString),
              UIApplication.shared.canOpenURL(url) else {
            lastMessage = "StikDebugが見つかりません。AppNextのJIT有効化から起動するか、StikDebugを入れてください。"
            return
        }
        UIApplication.shared.open(url)
        lastMessage = "StikDebugでJITを有効化しています。戻ってきたら状態を確認します。"
        pollForJIT()
    }

    /// StikDebug から戻った後に CS_DEBUGGED が立つまで短くポーリングする。
    private func pollForJIT() {
        Task { @MainActor in
            for _ in 0..<20 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                refreshProbe()
                if isJITAvailable {
                    lastMessage = "JITが有効になりました。"
                    return
                }
            }
        }
    }
}
