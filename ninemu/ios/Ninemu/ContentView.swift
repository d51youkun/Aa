// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    var body: some View {
        TabView {
            HomeMenuView()
                .tabItem { Label("ホーム", systemImage: "house") }
            ConsoleListView()
                .tabItem { Label("機種", systemImage: "gamecontroller") }
            JITView()
                .tabItem { Label("JIT", systemImage: "bolt") }
            InputMappingView()
                .tabItem { Label("操作", systemImage: "gamecontroller.fill") }
            SettingsView()
                .tabItem { Label("設定", systemImage: "gearshape") }
        }
    }
}

// MARK: - ライブラリ

struct LibraryView: View {
    @EnvironmentObject private var library: GameLibrary
    @State private var showingROMImporter = false

    var body: some View {
        NavigationStack {
            List {
                if library.games.isEmpty {
                    Section {
                        Text("まだゲームがありません。右上の＋からROMを取り込んでください。")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(Console.allCases) { console in
                    let items = library.games(for: console)
                    if !items.isEmpty {
                        Section(console.displayName) {
                            ForEach(items) { game in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(game.title)
                                        Text(game.url.lastPathComponent)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if !CoreRegistry.isImplemented(console) {
                                        Text("準備中")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .onDelete { offsets in
                                offsets.map { items[$0] }.forEach(library.delete)
                            }
                        }
                    }
                }
                if let message = library.lastMessage {
                    Section { Text(message).font(.footnote) }
                }
            }
            .navigationTitle("Ninemu")
            .toolbar {
                Button {
                    showingROMImporter = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("ROMを取り込む")
            }
            .fileImporter(isPresented: $showingROMImporter,
                          allowedContentTypes: [.data],
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result {
                    urls.forEach { library.importROM(from: $0, console: nil) }
                }
            }
            .refreshable { library.reload() }
        }
    }
}

// MARK: - 機種

struct ConsoleListView: View {
    @EnvironmentObject private var library: GameLibrary
    @EnvironmentObject private var jit: JITManager
    @State private var importTarget: Console?
    @State private var importKind: ImportKind = .rom

    enum ImportKind { case rom, save }

    var body: some View {
        NavigationStack {
            List(Console.allCases) { console in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(console.displayName)
                        Spacer()
                        Text(CoreRegistry.isImplemented(console) ? "対応済み" : "準備中")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 8) {
                        Text(console.jitRequirementLabel)
                        Text("ゲーム \(library.games(for: console).count) 本")
                        if console.jitRequirement != .notNeeded && !jit.isJITAvailable {
                            Text("JITなしでは遅くなります")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    HStack {
                        Button("ROMを取り込む") {
                            importKind = .rom
                            importTarget = console
                        }
                        Button("セーブを取り込む") {
                            importKind = .save
                            importTarget = console
                        }
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                }
                .padding(.vertical, 2)
            }
            .navigationTitle("機種")
            .fileImporter(isPresented: Binding(
                            get: { importTarget != nil },
                            set: { if !$0 { importTarget = nil } }),
                          allowedContentTypes: [.data],
                          allowsMultipleSelection: true) { result in
                guard let console = importTarget else { return }
                if case .success(let urls) = result {
                    for url in urls {
                        switch importKind {
                        case .rom: library.importROM(from: url, console: console)
                        case .save: library.importSave(from: url, console: console)
                        }
                    }
                }
                importTarget = nil
            }
        }
    }
}

// MARK: - JIT

struct JITView: View {
    @EnvironmentObject private var jit: JITManager

    var body: some View {
        NavigationStack {
            List {
                Section("状態") {
                    HStack {
                        Text("JIT")
                        Spacer()
                        Text(jit.stateLabel)
                            .foregroundStyle(jit.isJITAvailable ? .green : .secondary)
                    }
                    HStack {
                        Text("デバッガ接続")
                        Spacer()
                        Text(jit.debuggerAttached ? "あり" : "なし")
                            .foregroundStyle(.secondary)
                    }
                    Button("もう一度確認する") { jit.refreshProbe() }
                }
                Section("有効化") {
                    Button("内蔵JITを有効化") { jit.enableBuiltInJIT() }
                    Button("StikDebugを開く") { jit.openStikDebug() }
                    Text("AppNextから起動する場合は、AppNext側でNinemuのJITをONにして起動してください。明示的にOFFにした場合はその設定を尊重します。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("JITがなくてもファミコン〜DSはそのまま動きます。N64・3DS・ゲームキューブ・WiiはJITがあると大幅に速くなります。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let message = jit.lastMessage {
                    Section { Text(message).font(.footnote) }
                }
            }
            .navigationTitle("JIT")
            .onAppear { jit.refreshProbe() }
        }
    }
}

// MARK: - 設定

struct SettingsView: View {
    @EnvironmentObject private var sound: SoundEngine
    @AppStorage("homeTheme") private var themeRaw = HomeTheme.wiiU.rawValue
    @AppStorage("appAccent") private var accentRaw = AppAccent.blue.rawValue
    @AppStorage("speedAudio") private var speedAudioRaw = "mute"
    @AppStorage("videoFilter") private var filterRaw = "none"
    @AppStorage("dualLayout") private var layoutRaw = "vertical"
    @AppStorage("internalResolution") private var resolutionRaw = 1
    @AppStorage("autoFullscreen") private var autoFullscreen = true
    @AppStorage("respectSilent") private var respectSilent = true
    @AppStorage("upscale") private var upscaleRaw = 2
    @AppStorage("textureFilter") private var texFilterRaw = "standard"
    @AppStorage("msaa") private var msaaRaw = 0
    @AppStorage("integerScaling") private var integerScaling = true
    @AppStorage("adaptiveResolution") private var adaptiveResolution = true
    @AppStorage("refresh120") private var refresh120 = true
    @AppStorage("unlockFPS") private var unlockFPS = false
    @AppStorage("frameInterpolation") private var frameInterpolation = false
    @AppStorage("showFPS") private var showFPS = false

    var body: some View {
        NavigationStack {
            List {
                Section("Ninemu") {
                    HStack {
                        Text("バージョン")
                        Spacer()
                        Text("0.1.0")
                            .foregroundStyle(.secondary)
                    }
                    Text("ファミコンからWiiまでを1つのアプリで動かすエミュレータです。ROMやセーブデータは自分で用意したファイルを取り込んで使います。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("見た目と音") {
                    Picker("ホームテーマ", selection: $themeRaw) {
                        ForEach(HomeTheme.allCases) { t in
                            Text(t.displayName).tag(t.rawValue)
                        }
                    }
                    Picker("色", selection: $accentRaw) {
                        ForEach(AppAccent.allCases) { a in
                            Text(a.displayName).tag(a.rawValue)
                        }
                    }
                    Toggle("メニュー音", isOn: $sound.isEnabled)
                    Picker("倍速時の音声", selection: $speedAudioRaw) {
                        Text("ミュート").tag("mute")
                        Text("ピッチ維持").tag("pitch")
                        Text("そのまま").tag("raw")
                    }
                    Text("音は自作シンセ音です。ファイルアプリの「Ninemu / Sounds」に cursor / decide / back / launch / startup の音源（wav・mp3・m4a）を置くと差し替わります。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("セーブとチート") {
                    NavigationLink("セーブマネージャー") { SaveManagerView() }
                    NavigationLink("チート") { CheatView() }
                }
                Section("表示") {
                    Picker("フィルター", selection: $filterRaw) {
                        Text("なし").tag("none")
                        Text("CRT").tag("crt")
                        Text("携帯機画面").tag("handheld")
                        Text("シャープ").tag("sharp")
                    }
                    Picker("2画面レイアウト（DS/3DS）", selection: $layoutRaw) {
                        Text("上下").tag("vertical")
                        Text("左右").tag("horizontal")
                        Text("上画面のみ").tag("top")
                        Text("下画面のみ").tag("bottom")
                    }
                    Picker("内部解像度", selection: $resolutionRaw) {
                        Text("等倍").tag(1)
                        Text("2倍").tag(2)
                        Text("3倍").tag(3)
                        Text("4倍").tag(4)
                    }
                    Picker("アップスケーリング", selection: $upscaleRaw) {
                        Text("等倍").tag(1)
                        Text("2倍").tag(2)
                        Text("3倍").tag(3)
                        Text("4倍（4K目標）").tag(4)
                    }
                    Picker("テクスチャフィルタ", selection: $texFilterRaw) {
                        Text("標準").tag("standard")
                        Text("バイリニア").tag("bilinear")
                        Text("ニアレスト").tag("nearest")
                    }
                    Picker("MSAA", selection: $msaaRaw) {
                        Text("なし").tag(0)
                        Text("2x").tag(2)
                        Text("4x").tag(4)
                        Text("8x").tag(8)
                    }
                    Toggle("整数スケーリング（2D）", isOn: $integerScaling)
                    Toggle("適応解像度（重い時に自動で下げる）", isOn: $adaptiveResolution)
                    Toggle("120Hz表示（ProMotion）", isOn: $refresh120)
                    Toggle("フレームレート上限解放", isOn: $unlockFPS)
                    Toggle("フレーム補間（遅延が増えます）", isOn: $frameInterpolation)
                    Toggle("FPS表示", isOn: $showFPS)
                    Toggle("自動フルスクリーン", isOn: $autoFullscreen)
                    Toggle("サイレントモードを尊重", isOn: $respectSilent)
                }
                Section("データの場所") {
                    Text("ゲーム: ファイルアプリの「Ninemu / Games / 機種名」")
                    Text("セーブ: ファイルアプリの「Ninemu / Saves / 機種名」")
                    Text("音源: ファイルアプリの「Ninemu / Sounds」")
                }
                .font(.footnote)
                Section("ライセンス") {
                    Text("Ninemu本体はGPL-3.0-or-laterです。組み込む各コアのライセンス表記は、コア実装時にこの画面へ追加します。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("設定")
        }
    }
}
