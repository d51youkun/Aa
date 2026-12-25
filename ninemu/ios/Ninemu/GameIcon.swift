// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import UIKit

/// ゲームアイコンの取得。
/// 可能な機種では ROM 内蔵のバナー／アイコンを抽出する（方式は docs/architecture.md）。
/// 取れない機種・未実装の間は、タイトル文字＋機種カラーの生成アイコンを表示する。
enum GameIconProvider {
    /// 抽出済みアイコンのキャッシュ先: Documents/Icons/<機種>/<タイトル>.png
    static func cachedIconURL(for game: GameItem) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Icons/\(game.console.folderName)/\(game.title).png")
    }

    static func iconImage(for game: GameItem) -> UIImage? {
        let url = cachedIconURL(for: game)
        if let image = UIImage(contentsOfFile: url.path) { return image }
        // TODO: 機種別抽出（DS/3DS アイコン、GC/Wii バナー等）を実装し、
        // 結果を cachedIconURL へ保存する。抽出は ROM を読むだけで書き換えない。
        return nil
    }
}

struct GameIconView: View {
    let game: GameItem
    var size: CGFloat = 72

    var body: some View {
        Group {
            if let image = GameIconProvider.iconImage(for: game) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [game.console.themeColor,
                                            game.console.themeColor.opacity(0.55)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    VStack(spacing: 2) {
                        Text(String(game.title.prefix(2)))
                            .font(.system(size: size * 0.32, weight: .bold))
                            .foregroundStyle(.white)
                        Text(game.console.shortName)
                            .font(.system(size: size * 0.16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.22)
                .strokeBorder(.white.opacity(0.35), lineWidth: 1)
        )
    }
}
