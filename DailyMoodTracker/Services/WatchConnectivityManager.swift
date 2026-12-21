//
//  WatchConnectivityManager.swift
//  DailyMoodTracker
//
//  Receives mood entries logged from the Apple Watch companion app via WatchConnectivity
//

import Foundation
import WatchConnectivity

final class WatchConnectivityManager: NSObject, WCSessionDelegate {
    static let shared = WatchConnectivityManager()

    private weak var dataManager: DataManager?

    private override init() {
        super.init()
    }

    /// Activate WatchConnectivity session and attach the shared DataManager
    func activate(dataManager: DataManager) {
        self.dataManager = dataManager
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    // MARK: - WCSessionDelegate

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        if let error = error {
            print("❌ WatchConnectivity activation error: \(error.localizedDescription)")
        } else if activationState == .activated {
            syncContextToWatch()
        }
    }

    /// Push custom emojis, custom mood profiles, and today's entries summary to the Watch app
    func syncContextToWatch() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }

        let customEmojis = UserDefaults.standard.stringArray(forKey: "savedCustomEmojis") ?? []
        let profilesPayload: [[String: Any]] = MoodThemeManager.shared.customProfiles.values.map { profile in
            [
                "emoji": profile.emoji,
                "name": profile.name,
                "colorHex": profile.colorHex,
                "spectrumMoodRaw": profile.spectrumMoodRaw ?? profile.baseSpectrumMood.rawValue
            ]
        }

        let sendContext: ([MoodEntry]) -> Void = { entries in
            let calendar = Calendar.current
            let todayEntriesPayload: [[String: Any]] = entries
                .filter { calendar.isDateInToday($0.date) }
                .sorted { $0.date > $1.date }
                .map { entry in
                    var dict: [String: Any] = [
                        "id": entry.id.uuidString,
                        "date": entry.date.timeIntervalSince1970,
                        "mood": entry.mood.rawValue,
                        "note": entry.note
                    ]
                    if let customEmoji = entry.customEmoji { dict["customEmoji"] = customEmoji }
                    if let spectrumMood = entry.spectrumMood { dict["spectrumMood"] = spectrumMood }
                    if let customMoodName = entry.customMoodName { dict["customMoodName"] = customMoodName }
                    if let customColorHex = entry.customColorHex { dict["customColorHex"] = customColorHex }
                    return dict
                }

            let reminderEnabled = UserDefaults.standard.bool(forKey: "dailyReminderEnabled")
            let reminderDate: Date = {
                if let saved = UserDefaults.standard.object(forKey: "reminderTime") as? Date {
                    return saved
                }
                var comps = DateComponents()
                comps.hour = 20
                comps.minute = 0
                return Calendar.current.date(from: comps) ?? Date()
            }()
            let reminderComponents = Calendar.current.dateComponents([.hour, .minute], from: reminderDate)
            let reminderHour = reminderComponents.hour ?? 20
            let reminderMinute = reminderComponents.minute ?? 0

            let context: [String: Any] = [
                "savedCustomEmojis": customEmojis,
                "customProfiles": profilesPayload,
                "todayEntries": todayEntriesPayload,
                "reminderEnabled": reminderEnabled,
                "reminderHour": reminderHour,
                "reminderMinute": reminderMinute,
                "updatedAt": Date().timeIntervalSince1970
            ]

            do {
                try session.updateApplicationContext(context)
            } catch {
                print("⚠️ WatchConnectivity updateApplicationContext failed: \(error.localizedDescription)")
            }
        }

        if Thread.isMainThread {
            sendContext(dataManager?.entries ?? [])
        } else {
            DispatchQueue.main.async { [weak self] in
                sendContext(self?.dataManager?.entries ?? [])
            }
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        if session.activationState == .activated, session.isPaired, session.isWatchAppInstalled {
            syncContextToWatch()
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.activationState == .activated, session.isReachable {
            syncContextToWatch()
        }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handleIncomingPayload(userInfo)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleIncomingPayload(message)
    }

    func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        handleIncomingPayload(message)
        replyHandler(["status": "ok"])
    }

    // MARK: - Payload Decoding

    private func handleIncomingPayload(_ payload: [String: Any]) {
        if let action = payload["action"] as? String {
            if action == "requestSync" {
                syncContextToWatch()
                return
            }

            if action == "deleteEntry" {
                guard
                    let idString = payload["id"] as? String,
                    let id = UUID(uuidString: idString)
                else {
                    return
                }

                DispatchQueue.main.async { [weak self] in
                    guard let self, let dataManager = self.dataManager else { return }
                    if let entry = dataManager.entries.first(where: { $0.id == id }) {
                        dataManager.deleteEntry(entry)
                    }
                }
                return
            }
        }

        guard
            let idString = payload["id"] as? String,
            let id = UUID(uuidString: idString),
            let dateInterval = payload["date"] as? TimeInterval,
            let moodRaw = payload["mood"] as? String,
            let mood = MoodType(rawValue: moodRaw)
        else {
            return
        }

        let customEmoji = payload["customEmoji"] as? String
        let spectrumMood = payload["spectrumMood"] as? String
        let customMoodName = payload["customMoodName"] as? String
        let customColorHex = payload["customColorHex"] as? String
        let customShape = payload["customShape"] as? String
        let note = payload["note"] as? String ?? ""

        let entry = MoodEntry(
            id: id,
            date: Date(timeIntervalSince1970: dateInterval),
            mood: mood,
            customEmoji: customEmoji,
            spectrumMood: spectrumMood,
            customMoodName: customMoodName,
            customColorHex: customColorHex,
            customShape: customShape,
            note: note
        )

        DispatchQueue.main.async { [weak self] in
            self?.dataManager?.addEntryIfMissing(entry)
        }
    }
}
