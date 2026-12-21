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
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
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
        let note = payload["note"] as? String ?? ""

        let entry = MoodEntry(
            id: id,
            date: Date(timeIntervalSince1970: dateInterval),
            mood: mood,
            customEmoji: customEmoji,
            spectrumMood: spectrumMood,
            note: note
        )

        DispatchQueue.main.async { [weak self] in
            self?.dataManager?.addEntryIfMissing(entry)
        }
    }
}
