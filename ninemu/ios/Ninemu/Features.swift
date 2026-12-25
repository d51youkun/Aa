// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import SwiftUI

// ZETA / Manic EMU 相当機能の骨組み（docs/features.md）。
// コアが無い段階でも画面・設定・モデルは先に用意し、
// コア実装時に EmulatorCore のフックへ接続する。

// MARK: - セーブマネージャー

struct SaveStateItem: Identifiable {
    let url: URL
    let modified: Date
    var id: String { url.path }
    var isAuto: Bool { url.lastPathComponent.hasPrefix("auto") }
}

struct SaveManagerView: View {
    @EnvironmentObject private var library: GameLibrary
    @State private var console: Console = .gameBoyAdvance

    private var states: [SaveStateItem] {
        let dir = library.savesURL(for: console)
            .appendingPathComponent("states", isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.map {
            SaveStateItem(url: $0,
                          modified: (try? $0.resourceValues(
                            forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast)
        }.sorted { $0.modified > $1.modified }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("機種") {
                    Picker("機種", selection: $console) {
                        ForEach(Console.allCases) { c in Text(c.displayName).tag(c) }
                    }
                }
                Section("ステートセーブ（手動無制限＋自動50スロット）") {
                    if states.isEmpty {
                        Text("まだステートセーブがありません。コア実装後にここへ時刻別に並び、サムネイル付きでワンタップ復元できます。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(states) { item in
                        HStack {
                            Image(systemName: item.isAuto ? "clock.arrow.circlepath" : "bookmark")
                            VStack(alignment: .leading) {
                                Text(item.url.lastPathComponent)
                                Text(item.modified, style: .date)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("復元") {}
                                .disabled(true)
                        }
                    }
                }
                Section("セーブデータ") {
                    Text("バッテリーセーブの置換・復元は、機種画面の「セーブを取り込む」から行えます。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("セーブ")
        }
    }
}

// MARK: - チート

struct CheatCode: Identifiable, Codable {
    var id = UUID()
    var name: String
    var code: String
    var enabled: Bool = false
    var consoleRaw: String
}

@MainActor
final class CheatStore: ObservableObject {
    @Published var cheats: [CheatCode] = []

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("cheats.json")
    }

    init() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([CheatCode].self, from: data) {
            cheats = decoded
        }
    }

    func add(name: String, code: String, console: Console) {
        cheats.append(CheatCode(name: name, code: code, consoleRaw: console.rawValue))
        save()
    }

    func remove(_ cheat: CheatCode) {
        cheats.removeAll { $0.id == cheat.id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(cheats) {
            try? data.write(to: fileURL)
        }
    }
}

struct CheatView: View {
    @EnvironmentObject private var store: CheatStore
    @State private var console: Console = .gameBoyAdvance
    @State private var name = ""
    @State private var code = ""

    var body: some View {
        NavigationStack {
            List {
                Section("追加") {
                    Picker("機種", selection: $console) {
                        ForEach(Console.allCases) { c in Text(c.displayName).tag(c) }
                    }
                    TextField("名前", text: $name)
                    TextField("コード", text: $code)
                        .font(.system(.body, design: .monospaced))
                    Button("追加") {
                        guard !code.isEmpty else { return }
                        store.add(name: name.isEmpty ? "チート" : name,
                                  code: code, console: console)
                        name = ""; code = ""
                    }
                    Text("コードは自分で入力/インポートする形です。他社のチートDBは同梱しません。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("登録済み") {
                    ForEach($store.cheats) { $cheat in
                        Toggle(isOn: $cheat.enabled) {
                            VStack(alignment: .leading) {
                                Text(cheat.name)
                                Text(cheat.code)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        offsets.map { store.cheats[$0] }.forEach(store.remove)
                    }
                }
            }
            .navigationTitle("チート")
        }
    }
}
