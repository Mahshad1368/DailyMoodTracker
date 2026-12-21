//
//  MoodTrackerWatchApp.swift
//  MoodTrackerWatch Watch App
//
//  Watch App entry point
//

import SwiftUI

@main
struct MoodTrackerWatch_Watch_AppApp: App {
    init() {
        _ = WatchDataManager.shared
        WatchNotificationManager.shared.setup()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
