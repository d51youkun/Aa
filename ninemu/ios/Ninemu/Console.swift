// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// 対応機種。ファミコンから Wii まで。
/// 将来の機種追加はここに case を足すだけで済むよう、機種固有情報は
/// すべてこのレジストリに集約する（コア実装は EmulatorCore 側）。
enum Console: String, CaseIterable, Identifiable, Codable {
    case famicom
    case superFamicom
    case gameBoy
    case gameBoyColor
    case gameBoyAdvance
    case nintendo64
    case nintendoDS
    case nintendo3DS
    case gameCube
    case wii
    case virtualBoy

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .famicom: return "ファミコン"
        case .superFamicom: return "スーパーファミコン"
        case .gameBoy: return "ゲームボーイ"
        case .gameBoyColor: return "ゲームボーイカラー"
        case .gameBoyAdvance: return "ゲームボーイアドバンス"
        case .nintendo64: return "NINTENDO 64"
        case .nintendoDS: return "ニンテンドーDS"
        case .nintendo3DS: return "ニンテンドー3DS"
        case .gameCube: return "ゲームキューブ"
        case .wii: return "Wii"
        case .virtualBoy: return "バーチャルボーイ"
        }
    }

    var shortName: String {
        switch self {
        case .famicom: return "FC"
        case .superFamicom: return "SFC"
        case .gameBoy: return "GB"
        case .gameBoyColor: return "GBC"
        case .gameBoyAdvance: return "GBA"
        case .nintendo64: return "N64"
        case .nintendoDS: return "DS"
        case .nintendo3DS: return "3DS"
        case .gameCube: return "GC"
        case .wii: return "Wii"
        case .virtualBoy: return "VB"
        }
    }

    /// ROM として受け付ける拡張子（小文字）。
    var romExtensions: [String] {
        switch self {
        case .famicom: return ["nes", "fds", "unf", "unif"]
        case .superFamicom: return ["sfc", "smc", "fig", "swc"]
        case .gameBoy: return ["gb"]
        case .gameBoyColor: return ["gbc", "gb"]
        case .gameBoyAdvance: return ["gba"]
        case .nintendo64: return ["n64", "z64", "v64", "ndd"]
        case .nintendoDS: return ["nds", "dsi"]
        case .nintendo3DS: return ["3ds", "cci", "cxi", "app"]
        case .gameCube: return ["iso", "gcm", "gcz", "ciso", "rvz", "wbfs", "wia", "dol", "elf"]
        case .wii: return ["iso", "wbfs", "rvz", "wia", "wad", "ciso"]
        case .virtualBoy: return ["vb", "vboy"]
        }
    }

    /// セーブデータとして受け付ける拡張子（小文字）。
    /// 実形式の詳細は docs/cores.md を参照。
    var saveExtensions: [String] {
        switch self {
        case .famicom, .superFamicom, .gameBoy, .gameBoyColor,
             .gameBoyAdvance, .nintendo64, .virtualBoy:
            return ["sav", "srm", "eep", "fla", "mpk"]
        case .nintendoDS:
            return ["sav", "dsv"]
        case .nintendo3DS:
            return ["sav", "bin"]
        case .gameCube:
            return ["raw", "gci", "gcs", "sav"]
        case .wii:
            return ["bin", "sav"]
        }
    }

    /// JIT の必要度。軽い機種は JIT なしでも実用、重い機種は JIT 推奨。
    enum JITRequirement {
        case notNeeded      // JITなしで実用
        case recommended    // JITで大幅に速くなる
        case stronglyRecommended
    }

    var jitRequirement: JITRequirement {
        switch self {
        case .famicom, .superFamicom, .gameBoy, .gameBoyColor,
             .gameBoyAdvance, .virtualBoy:
            return .notNeeded
        case .nintendoDS:
            return .notNeeded
        case .nintendo64, .nintendo3DS:
            return .recommended
        case .gameCube, .wii:
            return .stronglyRecommended
        }
    }

    var jitRequirementLabel: String {
        switch jitRequirement {
        case .notNeeded: return "JIT不要"
        case .recommended: return "JIT推奨"
        case .stronglyRecommended: return "JIT強く推奨"
        }
    }

    /// Documents/Games/<folder> のフォルダ名。
    var folderName: String { rawValue }

    static func console(forROMExtension ext: String) -> Console? {
        let e = ext.lowercased()
        // 曖昧な拡張子（iso/bin等）は自動判定しない。機種を選んでから取り込む。
        let ambiguous: Set<String> = ["iso", "bin", "sav", "app", "elf", "dol"]
        if ambiguous.contains(e) { return nil }
        return allCases.first { $0.romExtensions.contains(e) }
    }
}
