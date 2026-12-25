// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// ホームメニュー。既定は Wii U ホーム画面風
/// （アイコングリッド＋下部メニューバー＋時計、青基調＋Liquid Glass）。
/// Wii風チャンネル / 3DS風 / DS風 / GC風 / シンプルにも切り替えられる。
/// ゲーム1本ごとにアイコンが並び、タップで起動画面（はじめる）、
/// 長押しでセーブ取り込み・削除。空き枠も表示する。
struct HomeMenuView: View {
    @EnvironmentObject private var library: GameLibrary
    @EnvironmentObject private var jit: JITManager
    @EnvironmentObject private var sound: SoundEngine
    @AppStorage("homeTheme") private var themeRaw = HomeTheme.wiiU.rawValue
    @State private var selectedConsole: Console? = nil // nil = すべて
    @State private var launchGame: GameItem?
    @State private var saveImportGame: GameItem?
    @State private var showingROMImporter = false
    @State private var now = Date()
    @AppStorage("speedMultiplier") private var speedMultiplier = 1.0
    @AppStorage("favorites") private var favoritesRaw = ""
    @State private var searchText = ""

    private var favorites: Set<String> {
        Set(favoritesRaw.split(separator: "\n").map(String.init))
    }

    private var theme: HomeTheme { HomeTheme(rawValue: themeRaw) ?? .wiiU }
    private var games: [GameItem] {
        var list = selectedConsole.map { library.games(for: $0) } ?? library.games
        if !searchText.isEmpty {
            list = list.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
        }
        // お気に入りを先頭へ
        return list.sorted {
            (favorites.contains($0.id) ? 0 : 1, $0.title)
                < (favorites.contains($1.id) ? 0 : 1, $1.title)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                background
                VStack(spacing: 0) {
                    header
                    consolePicker
                    TextField("ゲームを検索", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                        .padding(.horizontal)
                    grid
                    bottomBar
                }
            }
            .navigationBarHidden(true)
            .sheet(item: $launchGame) { game in
                LaunchView(game: game)
            }
            .fileImporter(isPresented: $showingROMImporter,
                          allowedContentTypes: [.data],
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result {
                    urls.forEach { library.importROM(from: $0, console: selectedConsole) }
                }
            }
            .fileImporter(isPresented: Binding(
                            get: { saveImportGame != nil },
                            set: { if !$0 { saveImportGame = nil } }),
                          allowedContentTypes: [.data],
                          allowsMultipleSelection: true) { result in
                if let game = saveImportGame, case .success(let urls) = result {
                    urls.forEach { library.importSave(from: $0, console: game.console) }
                }
                saveImportGame = nil
            }
            .onAppear {
                sound.play(.startup, theme: theme)
                Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in
                    Task { @MainActor in now = Date() }
                }
            }
        }
    }

    private var background: some View {
        LinearGradient(colors: [Color.blue.opacity(0.35), Color.blue.opacity(0.08),
                                Color(.systemBackground)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }

    private var header: some View {
        HStack {
            Text("Ninemu")
                .font(.title2.bold())
            Spacer()
            Text(now, style: .time)
                .font(.headline.monospacedDigit())
                .foregroundStyle(.secondary)
            Menu {
                Picker("テーマ", selection: $themeRaw) {
                    ForEach(HomeTheme.allCases) { t in
                        Text(t.displayName).tag(t.rawValue)
                    }
                }
            } label: {
                Image(systemName: "paintpalette")
                    .padding(8)
            }
            .ninemuGlass(cornerRadius: 14)
            .accessibilityLabel("テーマを選ぶ")
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var consolePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                pickerChip(title: "すべて", selected: selectedConsole == nil) {
                    selectedConsole = nil
                }
                ForEach(Console.allCases) { console in
                    pickerChip(title: console.shortName,
                               selected: selectedConsole == console) {
                        selectedConsole = console
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func pickerChip(title: String, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button {
            sound.play(.cursor, theme: theme)
            action()
        } label: {
            Text(title)
                .font(.subheadline.weight(selected ? .bold : .regular))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? .white : .primary)
                .background(selected ? Color.blue : Color.clear,
                            in: Capsule())
        }
        .ninemuGlass(cornerRadius: 18)
    }

    private var grid: some View {
        ScrollView {
            let columns = theme == .wii
                ? [GridItem(.adaptive(minimum: 170), spacing: 14)]
                : [GridItem(.adaptive(minimum: 96), spacing: 16)]
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(games) { game in
                    gameCell(game)
                }
                // 空き枠（Wii/Wii U メニュー風）
                ForEach(0..<emptySlotCount, id: \.self) { _ in
                    emptyCell
                }
            }
            .padding()
            if games.isEmpty {
                Text("ゲームがありません。下の＋からROMを取り込んでください。")
                    .foregroundStyle(.secondary)
                    .padding()
            }
            if let message = library.lastMessage {
                Text(message).font(.footnote).padding(.horizontal)
            }
        }
    }

    private var emptySlotCount: Int {
        let perRow = theme == .wii ? 4 : 6
        let remainder = games.count % perRow
        return remainder == 0 ? perRow : perRow - remainder
    }

    @ViewBuilder
    private func gameCell(_ game: GameItem) -> some View {
        Button {
            sound.play(.decide, theme: theme)
            launchGame = game
        } label: {
            if theme == .wii {
                // チャンネル枠（横長）
                HStack(spacing: 10) {
                    GameIconView(game: game, size: 52)
                    VStack(alignment: .leading) {
                        Text(game.title).lineLimit(2)
                        Text(game.console.displayName)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 76)
                .ninemuGlass(cornerRadius: 18)
            } else {
                VStack(spacing: 6) {
                    GameIconView(game: game, size: 76)
                    Text(game.title)
                        .font(.caption)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(height: 30, alignment: .top)
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                toggleFavorite(game)
            } label: {
                Label(favorites.contains(game.id) ? "お気に入り解除" : "お気に入り",
                      systemImage: "star")
            }
            Button {
                saveImportGame = game
            } label: {
                Label("セーブを取り込む", systemImage: "square.and.arrow.down")
            }
            Button(role: .destructive) {
                library.delete(game)
            } label: {
                Label("削除", systemImage: "trash")
            }
        }
    }

    private func toggleFavorite(_ game: GameItem) {
        var set = favorites
        if set.contains(game.id) { set.remove(game.id) } else { set.insert(game.id) }
        favoritesRaw = set.sorted().joined(separator: "\n")
    }

    private var emptyCell: some View {
        Group {
            if theme == .wii {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5]))
                    .frame(maxWidth: .infinity, minHeight: 76)
            } else {
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 17)
                        .strokeBorder(.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5]))
                        .frame(width: 76, height: 76)
                    Text(" ").font(.caption).frame(height: 30)
                }
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 28) {
            bottomButton(icon: "plus.circle.fill", label: "取り込む") {
                showingROMImporter = true
            }
            bottomButton(icon: jit.isJITAvailable ? "bolt.fill" : "bolt.slash",
                         label: jit.isJITAvailable ? "JIT有効" : "JITなし") {
                jit.refreshProbe()
            }
            bottomButton(icon: "forward.fill",
                         label: speedMultiplier == 1 ? "等速" : "\(Int(speedMultiplier))倍速") {
                // 等速 → 2倍 → 3倍 → 4倍 → 5倍 → 等速（コア対応範囲で頭打ち）
                speedMultiplier = speedMultiplier >= 5 ? 1 : speedMultiplier + 1
            }
            bottomButton(icon: "arrow.clockwise", label: "更新") {
                library.reload()
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .ninemuGlass(cornerRadius: 0)
    }

    private func bottomButton(icon: String, label: String,
                              action: @escaping () -> Void) -> some View {
        Button {
            sound.play(.cursor, theme: theme)
            action()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.title3)
                Text(label).font(.caption2)
            }
        }
    }
}

/// チャンネル起動画面（はじめるボタン）。
struct LaunchView: View {
    let game: GameItem
    @EnvironmentObject private var jit: JITManager
    @EnvironmentObject private var sound: SoundEngine
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    var body: some View {
        VStack(spacing: 20) {
            GameIconView(game: game, size: 128)
            Text(game.title).font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(game.console.displayName)
                .foregroundStyle(.secondary)
            if game.console.jitRequirement != .notNeeded && !jit.isJITAvailable {
                Text("JITが無効です。この機種はJITがあると大幅に速くなります。")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
            Button {
                sound.play(.launch, theme: .wiiU)
                if CoreRegistry.isImplemented(game.console) {
                    message = "起動します。"
                } else {
                    message = "\(game.console.displayName) のコアは準備中です。"
                }
            } label: {
                Text("はじめる")
                    .font(.headline)
                    .frame(maxWidth: 260)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)
            if let message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
            Text("倍速: ホーム下部のボタン、またはキーマッピング（押してる間／切替）で変更できます。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("もどる") {
                sound.play(.back, theme: .wiiU)
                dismiss()
            }
        }
        .padding(28)
        .presentationDetents([.medium, .large])
    }
}
