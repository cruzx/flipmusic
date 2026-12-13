//
//  musicfindApp.swift
//  musicfind
//
//  Created by 项程锦 on 2026/6/30.
//

import SwiftUI

@main
struct musicfindApp: App {
#if DEBUG
    init() {
        if ProcessInfo.processInfo.arguments.contains("--duo-home") {
            UserDefaults.standard.set(true, forKey: "duoOuterLayoutEnabled")
        }
    }
#endif
    @State private var economyMode = Self.shouldReduceEffects

    private static var shouldReduceEffects: Bool {
        let device = ProcessInfo.processInfo
        return device.isLowPowerModeEnabled || device.thermalState == .serious || device.thermalState == .critical
    }

    var body: some Scene {
        WindowGroup {
            Group {
#if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--ink-demo") {
                    InkDemo()
                } else if ProcessInfo.processInfo.arguments.contains("--record-rack-preview") {
                    RecordRackPreview()
                } else if ProcessInfo.processInfo.arguments.contains("--card-surge-test") {
                    CardSongSurgePreview()
                } else if ProcessInfo.processInfo.arguments.contains("--flex-preview") {
                    FlexPlayerPreview()
                } else {
                    ContentView()
                }
#else
                ContentView()
#endif
            }
            .environment(\.playerEconomyMode, economyMode)
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                economyMode = Self.shouldReduceEffects
            }
            .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                economyMode = Self.shouldReduceEffects
            }
        }
    }
}
