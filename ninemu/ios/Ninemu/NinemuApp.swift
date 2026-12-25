// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

@main
struct NinemuApp: App {
    @StateObject private var library = GameLibrary()
    @StateObject private var jit = JITManager()
    @StateObject private var sound = SoundEngine()
    @StateObject private var inputStore = InputMappingStore()
    @AppStorage("appAccent") private var accentRaw = AppAccent.blue.rawValue

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .environmentObject(jit)
                .environmentObject(sound)
                .environmentObject(inputStore)
                .tint((AppAccent(rawValue: accentRaw) ?? .blue).color)
                .onAppear {
                    library.reload()
                    jit.refreshProbe()
                }
        }
    }
}
