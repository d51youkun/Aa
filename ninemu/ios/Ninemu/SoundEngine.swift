// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import AVFoundation

/// メニュー音。任天堂の音源は同梱せず、雰囲気を再現した自作シンセ音を鳴らす。
/// ユーザーが Documents/Sounds/<テーマ>/<名前>.wav|mp3|m4a を置くと差し替わる。
@MainActor
final class SoundEngine: ObservableObject {
    enum Effect: String, CaseIterable {
        case cursor   // カーソル移動
        case decide   // 決定
        case back     // 戻る
        case launch   // ゲーム起動
        case startup  // ホーム登場
    }

    @Published var isEnabled: Bool = true

    private var players: [String: AVAudioPlayer] = [:]

    private var soundsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sounds", isDirectory: true)
    }

    func play(_ effect: Effect, theme: HomeTheme) {
        guard isEnabled else { return }
        if let custom = customSoundURL(effect: effect, theme: theme),
           let player = try? AVAudioPlayer(contentsOf: custom) {
            players[effect.rawValue] = player
            player.play()
            return
        }
        playSynth(effect)
    }

    /// 差し替え用カスタム音源を探す（テーマ別 → 共通の順）。
    private func customSoundURL(effect: Effect, theme: HomeTheme) -> URL? {
        let fm = FileManager.default
        for dir in [soundsDirectory.appendingPathComponent(theme.rawValue),
                    soundsDirectory] {
            for ext in ["wav", "mp3", "m4a", "caf"] {
                let url = dir.appendingPathComponent("\(effect.rawValue).\(ext)")
                if fm.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }

    /// 自作シンセ音（サイン波の短い音程列を WAV として生成して再生）。
    private func playSynth(_ effect: Effect) {
        let notes: [(frequency: Double, duration: Double)]
        switch effect {
        case .cursor:  notes = [(880, 0.05)]
        case .decide:  notes = [(660, 0.07), (990, 0.10)]
        case .back:    notes = [(660, 0.07), (440, 0.10)]
        case .launch:  notes = [(523, 0.09), (659, 0.09), (784, 0.09), (1047, 0.18)]
        case .startup: notes = [(392, 0.12), (523, 0.12), (659, 0.12), (784, 0.25)]
        }
        guard let data = Self.makeWAV(notes: notes),
              let player = try? AVAudioPlayer(data: data) else { return }
        players[effect.rawValue] = player
        player.play()
    }

    /// 44.1kHz 16bit モノラル WAV を生成する。音量は控えめ、減衰付き。
    static func makeWAV(notes: [(frequency: Double, duration: Double)]) -> Data? {
        let sampleRate = 44100.0
        var samples: [Int16] = []
        for note in notes {
            let count = Int(sampleRate * note.duration)
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let envelope = 1.0 - Double(i) / Double(max(count, 1))
                let value = sin(2 * Double.pi * note.frequency * t) * envelope * 0.25
                samples.append(Int16(max(-1, min(1, value)) * 32767))
            }
        }
        var data = Data()
        func append32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func append16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        let byteCount = UInt32(samples.count * 2)
        data.append(Data("RIFF".utf8)); append32(36 + byteCount)
        data.append(Data("WAVE".utf8))
        data.append(Data("fmt ".utf8)); append32(16); append16(1); append16(1)
        append32(UInt32(sampleRate)); append32(UInt32(sampleRate) * 2)
        append16(2); append16(16)
        data.append(Data("data".utf8)); append32(byteCount)
        for s in samples { var x = s.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        return data
    }
}
