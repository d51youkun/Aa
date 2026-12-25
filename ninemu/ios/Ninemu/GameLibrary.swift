// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

struct GameItem: Identifiable, Hashable {
    let console: Console
    let url: URL
    var id: String { url.path }
    var title: String { url.deletingPathExtension().lastPathComponent }
    var fileSize: Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }
}

/// ROM / セーブデータの管理。
/// 配置: Documents/Games/<機種>/ に ROM、Documents/Saves/<機種>/ にセーブ。
/// ファイルアプリからも見える（UIFileSharingEnabled）。
@MainActor
final class GameLibrary: ObservableObject {
    @Published private(set) var games: [GameItem] = []
    @Published var lastMessage: String?

    private let fm = FileManager.default

    var documentsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    func gamesURL(for console: Console) -> URL {
        documentsURL.appendingPathComponent("Games/\(console.folderName)", isDirectory: true)
    }

    func savesURL(for console: Console) -> URL {
        documentsURL.appendingPathComponent("Saves/\(console.folderName)", isDirectory: true)
    }

    func ensureDirectories() {
        for console in Console.allCases {
            try? fm.createDirectory(at: gamesURL(for: console), withIntermediateDirectories: true)
            try? fm.createDirectory(at: savesURL(for: console), withIntermediateDirectories: true)
        }
    }

    func reload() {
        ensureDirectories()
        var found: [GameItem] = []
        for console in Console.allCases {
            let dir = gamesURL(for: console)
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            for file in files where console.romExtensions.contains(file.pathExtension.lowercased()) {
                found.append(GameItem(console: console, url: file))
            }
        }
        games = found.sorted {
            ($0.console.shortName, $0.title) < ($1.console.shortName, $1.title)
        }
    }

    func games(for console: Console) -> [GameItem] {
        games.filter { $0.console == console }
    }

    /// ROM を取り込む。機種が nil の場合は拡張子から自動判定する。
    @discardableResult
    func importROM(from source: URL, console: Console?) -> Bool {
        let ext = source.pathExtension.lowercased()
        guard let target = console ?? Console.console(forROMExtension: ext) else {
            lastMessage = "機種を判定できませんでした。機種を選んでから取り込んでください。"
            return false
        }
        return copyInto(source, directory: gamesURL(for: target),
                        successMessage: "\(target.displayName) に「\(source.lastPathComponent)」を取り込みました。")
    }

    /// セーブデータを取り込む。対象機種は必須（拡張子が曖昧なため）。
    @discardableResult
    func importSave(from source: URL, console: Console) -> Bool {
        copyInto(source, directory: savesURL(for: console),
                 successMessage: "\(console.displayName) のセーブ「\(source.lastPathComponent)」を取り込みました。")
    }

    private func copyInto(_ source: URL, directory: URL, successMessage: String) -> Bool {
        ensureDirectories()
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let destination = directory.appendingPathComponent(source.lastPathComponent)
        do {
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.copyItem(at: source, to: destination)
            lastMessage = successMessage
            reload()
            return true
        } catch {
            lastMessage = "取り込みに失敗しました: \(error.localizedDescription)"
            return false
        }
    }

    func delete(_ game: GameItem) {
        try? fm.removeItem(at: game.url)
        reload()
    }
}
