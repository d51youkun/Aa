// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// ホームメニューのテーマ。既定は Wii U ホーム画面風（青基調）。
/// 任天堂の素材・ロゴは使わず、レイアウトと雰囲気だけを再現する。
enum HomeTheme: String, CaseIterable, Identifiable {
    case wiiU      // 既定: アイコングリッド＋下部メニューバー＋時計、青基調
    case wii       // チャンネルグリッド（横長枠）
    case nintendo3DS
    case nintendoDS
    case gameCube
    case simple    // メニューを持たない機種向け共通

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .wiiU: return "Wii U風（既定）"
        case .wii: return "Wii風"
        case .nintendo3DS: return "3DS風"
        case .nintendoDS: return "DS風"
        case .gameCube: return "GC風"
        case .simple: return "シンプル"
        }
    }

    /// 機種ごとの既定テーマ。全体の既定は Wii U 風。
    static func `default`(for console: Console?) -> HomeTheme {
        guard let console else { return .wiiU }
        switch console {
        case .wii: return .wii
        case .nintendo3DS: return .nintendo3DS
        case .nintendoDS: return .nintendoDS
        case .gameCube: return .gameCube
        default: return .wiiU
        }
    }
}

/// アプリ全体の色。既定は青。設定で変更しても既定は青のまま。
enum AppAccent: String, CaseIterable, Identifiable {
    case blue, purple, green, orange, pink
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .blue: return .blue
        case .purple: return .purple
        case .green: return .green
        case .orange: return .orange
        case .pink: return .pink
        }
    }
    var displayName: String {
        switch self {
        case .blue: return "青（既定）"
        case .purple: return "紫"
        case .green: return "緑"
        case .orange: return "オレンジ"
        case .pink: return "ピンク"
        }
    }
}

extension Console {
    /// 生成アイコン用の機種カラー。
    var themeColor: Color {
        switch self {
        case .famicom: return .red
        case .superFamicom: return .purple
        case .gameBoy: return .green
        case .gameBoyColor: return .teal
        case .gameBoyAdvance: return .indigo
        case .nintendo64: return .gray
        case .nintendoDS: return .cyan
        case .nintendo3DS: return .mint
        case .gameCube: return .purple
        case .wii: return .blue
        case .virtualBoy: return .red
        }
    }
}

/// Liquid Glass（iOS 26 の本物 glassEffect）。古い OS では素材感を寄せた
/// ultraThinMaterial にフォールバックする。偽ガラスは作らない。
struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content.background(.ultraThinMaterial,
                               in: RoundedRectangle(cornerRadius: cornerRadius))
        }
    }
}

extension View {
    func ninemuGlass(cornerRadius: CGFloat = 20) -> some View {
        modifier(GlassBackground(cornerRadius: cornerRadius))
    }
}
