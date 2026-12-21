//
//  WatchDataManager.swift
//  MoodTrackerWatch Watch App
//
//  Data manager for Watch app with 8 Spectrum moods, custom emojis, and two-way WCSession sync
//

import Foundation
import Combine
import SwiftUI
import WatchConnectivity
import UserNotifications

// MARK: - Watch Mood Option (8 Spectrum + Synced Custom Emojis)

struct WatchMoodOption: Identifiable, Equatable, Hashable {
    let id: String
    let emoji: String
    let name: String
    let colorHex: String
    let spectrumMoodRaw: String
    let mappedMood: MoodType
    let isCustom: Bool
    let storageCustomEmoji: String?
    let clayAssetName: String?

    var color: Color {
        Color(watchHex: colorHex)
    }

    var triggersBreathing: Bool {
        spectrumMoodRaw == "angry" || spectrumMoodRaw == "sad" || spectrumMoodRaw == "anxious"
    }

    static let coreSpectrumOptions: [WatchMoodOption] = [
        WatchMoodOption(
            id: "amazing",
            emoji: "🤩",
            name: "Amazing",
            colorHex: "D9B66F",
            spectrumMoodRaw: "amazing",
            mappedMood: .happy,
            isCustom: false,
            storageCustomEmoji: "🤩",
            clayAssetName: "mood_starstruck"
        ),
        WatchMoodOption(
            id: "happy",
            emoji: "😊",
            name: "Happy",
            colorHex: "DC997D",
            spectrumMoodRaw: "happy",
            mappedMood: .happy,
            isCustom: false,
            storageCustomEmoji: nil,
            clayAssetName: "mood_happy"
        ),
        WatchMoodOption(
            id: "calm",
            emoji: "😌",
            name: "Calm",
            colorHex: "8EAD9C",
            spectrumMoodRaw: "calm",
            mappedMood: .happy,
            isCustom: false,
            storageCustomEmoji: "😌",
            clayAssetName: "mood_relieved"
        ),
        WatchMoodOption(
            id: "neutral",
            emoji: "😐",
            name: "Neutral",
            colorHex: "B2A5BD",
            spectrumMoodRaw: "neutral",
            mappedMood: .neutral,
            isCustom: false,
            storageCustomEmoji: nil,
            clayAssetName: "mood_neutral"
        ),
        WatchMoodOption(
            id: "sad",
            emoji: "😔",
            name: "Sad",
            colorHex: "8299B1",
            spectrumMoodRaw: "sad",
            mappedMood: .sad,
            isCustom: false,
            storageCustomEmoji: nil,
            clayAssetName: "mood_sad"
        ),
        WatchMoodOption(
            id: "anxious",
            emoji: "😰",
            name: "Anxious",
            colorHex: "947E9F",
            spectrumMoodRaw: "anxious",
            mappedMood: .sad,
            isCustom: false,
            storageCustomEmoji: "😰",
            clayAssetName: "mood_anxious"
        ),
        WatchMoodOption(
            id: "angry",
            emoji: "😡",
            name: "Angry",
            colorHex: "BE7265",
            spectrumMoodRaw: "angry",
            mappedMood: .angry,
            isCustom: false,
            storageCustomEmoji: nil,
            clayAssetName: "mood_angry"
        ),
        WatchMoodOption(
            id: "tired",
            emoji: "😴",
            name: "Tired",
            colorHex: "929EA3",
            spectrumMoodRaw: "tired",
            mappedMood: .sleepy,
            isCustom: false,
            storageCustomEmoji: nil,
            clayAssetName: "mood_sleepy"
        )
    ]

    static func spectrumOption(for raw: String?) -> WatchMoodOption? {
        guard let raw else { return nil }
        return coreSpectrumOptions.first { $0.spectrumMoodRaw == raw }
    }

    static func spectrumOption(for mood: MoodType) -> WatchMoodOption {
        switch mood {
        case .happy: return coreSpectrumOptions[1]
        case .neutral: return coreSpectrumOptions[3]
        case .sad: return coreSpectrumOptions[4]
        case .angry: return coreSpectrumOptions[6]
        case .sleepy: return coreSpectrumOptions[7]
        }
    }
}

// MARK: - Watch Custom Profile

struct WatchCustomMoodProfile: Codable, Equatable {
    let emoji: String
    let name: String
    let colorHex: String
    let spectrumMoodRaw: String
}

// MARK: - Watch Timeline Entry

struct WatchTimelineEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let date: Date
    let mood: MoodType
    let customEmoji: String?
    let spectrumMood: String?
    let customMoodName: String?
    let customColorHex: String?
    let note: String

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter
    }()

    var formattedTime: String {
        Self.timeFormatter.string(from: date)
    }

    var displayEmoji: String {
        if let customEmoji, !customEmoji.isEmpty {
            return customEmoji
        }
        if let option = WatchMoodOption.spectrumOption(for: spectrumMood) {
            return option.emoji
        }
        return mood.emoji
    }

    var clayAssetName: String? {
        let emoji = displayEmoji
        if let exact = WatchMoodOption.coreSpectrumOptions.first(where: { $0.emoji == emoji }) {
            return exact.clayAssetName
        }
        if customEmoji == nil || customEmoji?.isEmpty == true {
            if let sm = WatchMoodOption.spectrumOption(for: spectrumMood) {
                return sm.clayAssetName
            }
            return WatchMoodOption.spectrumOption(for: mood).clayAssetName
        }
        return nil
    }

    var displayName: String {
        if let customMoodName, !customMoodName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return customMoodName
        }
        if let option = WatchMoodOption.spectrumOption(for: spectrumMood) {
            return option.name
        }
        return WatchMoodOption.spectrumOption(for: mood).name
    }

    var accentColor: Color {
        if let customColorHex, !customColorHex.isEmpty {
            return Color(watchHex: customColorHex)
        }
        if let option = WatchMoodOption.spectrumOption(for: spectrumMood) {
            return option.color
        }
        return WatchMoodOption.spectrumOption(for: mood).color
    }
}

// MARK: - Watch Data Manager

final class WatchDataManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchDataManager()

    @Published var moodOptions: [WatchMoodOption] = WatchMoodOption.coreSpectrumOptions
    @Published var todayEntries: [WatchTimelineEntry] = []

    private let appGroupID = "group.com.aibymm.moodflex"
    private let sharedEntriesKey = "moodEntries"
    private let watchEntriesKey = "watchTimelineEntries_v2"
    private let customEmojisKey = "watchSavedCustomEmojis_v2"
    private let customProfilesKey = "watchCustomMoodProfiles_v2"

    private let sharedDefaults: UserDefaults?
    private let watchDefaults = UserDefaults.standard

    private var savedCustomEmojis: [String] = []
    private var customProfiles: [String: WatchCustomMoodProfile] = [:]

    override init() {
        self.sharedDefaults = UserDefaults(suiteName: appGroupID)
        super.init()

        loadPersistedCustomMoods()
        loadEntries()

        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
    }

    // MARK: - Persistence & Loading

    private func loadPersistedCustomMoods() {
        savedCustomEmojis = watchDefaults.stringArray(forKey: customEmojisKey) ?? []
        if let data = watchDefaults.data(forKey: customProfilesKey),
           let decoded = try? JSONDecoder().decode([String: WatchCustomMoodProfile].self, from: data) {
            customProfiles = decoded
        }
        rebuildMoodOptions()
    }

    private func persistCustomMoods() {
        watchDefaults.set(savedCustomEmojis, forKey: customEmojisKey)
        if let data = try? JSONEncoder().encode(customProfiles) {
            watchDefaults.set(data, forKey: customProfilesKey)
        }
        rebuildMoodOptions()
    }

    private func rebuildMoodOptions() {
        let lockedCoreRaw = ["happy", "neutral", "sad", "angry", "tired"]
        let replaceableExtraRaw = ["amazing", "calm", "anxious"]

        let byRaw = Dictionary(uniqueKeysWithValues: WatchMoodOption.coreSpectrumOptions.map { ($0.spectrumMoodRaw, $0) })
        var seenEmojis = Set<String>()
        var result: [WatchMoodOption] = []

        for raw in lockedCoreRaw {
            if let option = byRaw[raw], seenEmojis.insert(option.emoji).inserted {
                result.append(option)
            }
        }

        let uniqueCustom = savedCustomEmojis.filter { seenEmojis.insert($0).inserted }
        let remainingExtraCount = max(0, replaceableExtraRaw.count - uniqueCustom.count)

        for raw in replaceableExtraRaw.prefix(remainingExtraCount) {
            if let option = byRaw[raw], seenEmojis.insert(option.emoji).inserted {
                result.append(option)
            }
        }

        for emoji in uniqueCustom {
            let profile = customProfiles[emoji]
            let baseSpectrum = WatchMoodOption.spectrumOption(for: profile?.spectrumMoodRaw)
                ?? WatchMoodOption.coreSpectrumOptions[3] // neutral
            let resolvedName: String = {
                if let name = profile?.name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return name
                }
                return baseSpectrum.name
            }()
            let resolvedHex = profile?.colorHex ?? baseSpectrum.colorHex

            result.append(
                WatchMoodOption(
                    id: "custom_\(emoji)",
                    emoji: emoji,
                    name: resolvedName,
                    colorHex: resolvedHex,
                    spectrumMoodRaw: baseSpectrum.spectrumMoodRaw,
                    mappedMood: baseSpectrum.mappedMood,
                    isCustom: true,
                    storageCustomEmoji: emoji,
                    clayAssetName: nil
                )
            )
        }

        moodOptions = result
    }

    /// Load today's entries from Watch UserDefaults (with App Group fallback)
    func loadEntries() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        var entriesById: [UUID: WatchTimelineEntry] = [:]

        if let data = watchDefaults.data(forKey: watchEntriesKey),
           let decoded = try? JSONDecoder().decode([WatchTimelineEntry].self, from: data) {
            for entry in decoded where calendar.isDate(entry.date, inSameDayAs: today) {
                entriesById[entry.id] = entry
            }
        }

        if let sharedDefaults = sharedDefaults,
           let data = sharedDefaults.data(forKey: sharedEntriesKey),
           let sharedEntries = try? JSONDecoder().decode([SharedMoodEntry].self, from: data) {
            for shared in sharedEntries where calendar.isDate(shared.date, inSameDayAs: today) {
                if entriesById[shared.id] == nil {
                    entriesById[shared.id] = WatchTimelineEntry(
                        id: shared.id,
                        date: shared.date,
                        mood: shared.mood,
                        customEmoji: nil,
                        spectrumMood: WatchMoodOption.spectrumOption(for: shared.mood).spectrumMoodRaw,
                        customMoodName: nil,
                        customColorHex: nil,
                        note: shared.note
                    )
                }
            }
        }

        todayEntries = entriesById.values.sorted { $0.date > $1.date }
    }

    private func persistWatchEntries(_ entries: [WatchTimelineEntry]) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let filtered = entries
            .filter { calendar.isDate($0.date, inSameDayAs: today) }
            .sorted { $0.date > $1.date }

        if let data = try? JSONEncoder().encode(filtered) {
            watchDefaults.set(data, forKey: watchEntriesKey)
        }
        todayEntries = filtered
    }

    // MARK: - Logging

    func logMood(_ option: WatchMoodOption) {
        let entryId = UUID()
        let now = Date()
        let customEmoji = option.isCustom ? option.emoji : option.storageCustomEmoji
        let customMoodName = option.isCustom ? option.name : nil

        let watchEntry = WatchTimelineEntry(
            id: entryId,
            date: now,
            mood: option.mappedMood,
            customEmoji: customEmoji,
            spectrumMood: option.spectrumMoodRaw,
            customMoodName: customMoodName,
            customColorHex: option.colorHex,
            note: "Logged from Apple Watch"
        )

        var updated = todayEntries
        updated.insert(watchEntry, at: 0)
        persistWatchEntries(updated)

        // Also update shared App Group entries if available
        if let sharedDefaults = sharedDefaults {
            var allShared: [SharedMoodEntry] = []
            if let data = sharedDefaults.data(forKey: sharedEntriesKey),
               let decoded = try? JSONDecoder().decode([SharedMoodEntry].self, from: data) {
                allShared = decoded
            }
            let sharedEntry = SharedMoodEntry(
                id: entryId,
                date: now,
                mood: option.mappedMood,
                note: "Logged from Apple Watch"
            )
            allShared.insert(sharedEntry, at: 0)
            if let encoded = try? JSONEncoder().encode(allShared) {
                sharedDefaults.set(encoded, forKey: sharedEntriesKey)
            }
        }

        sendEntryToPhone(watchEntry)
    }

    func deleteEntry(_ entry: WatchTimelineEntry) {
        let updated = todayEntries.filter { $0.id != entry.id }
        persistWatchEntries(updated)

        // Also remove from shared App Group entries if available
        if let sharedDefaults = sharedDefaults,
           let data = sharedDefaults.data(forKey: sharedEntriesKey),
           var allShared = try? JSONDecoder().decode([SharedMoodEntry].self, from: data) {
            allShared.removeAll { $0.id == entry.id }
            if let encoded = try? JSONEncoder().encode(allShared) {
                sharedDefaults.set(encoded, forKey: sharedEntriesKey)
            }
        }

        sendDeleteToPhone(entry.id)
    }

    private func sendDeleteToPhone(_ id: UUID) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        let payload: [String: Any] = [
            "action": "deleteEntry",
            "id": id.uuidString
        ]

        session.transferUserInfo(payload)
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        }
    }

    private func sendEntryToPhone(_ entry: WatchTimelineEntry) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        var payload: [String: Any] = [
            "id": entry.id.uuidString,
            "date": entry.date.timeIntervalSince1970,
            "mood": entry.mood.rawValue,
            "note": entry.note
        ]
        if let customEmoji = entry.customEmoji {
            payload["customEmoji"] = customEmoji
        }
        if let spectrumMood = entry.spectrumMood {
            payload["spectrumMood"] = spectrumMood
        }
        if let customMoodName = entry.customMoodName {
            payload["customMoodName"] = customMoodName
        }
        if let customColorHex = entry.customColorHex {
            payload["customColorHex"] = customColorHex
        }

        session.transferUserInfo(payload)
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        }
    }

    // MARK: - Incoming Sync Handling

    private func handleIncomingContext(_ context: [String: Any]) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            var didUpdateCustom = false

            if let emojis = context["savedCustomEmojis"] as? [String] {
                self.savedCustomEmojis = emojis
                didUpdateCustom = true
            }

            if let rawProfiles = context["customProfiles"] as? [[String: Any]] {
                var parsed: [String: WatchCustomMoodProfile] = [:]
                for dict in rawProfiles {
                    guard let emoji = dict["emoji"] as? String else { continue }
                    let name = dict["name"] as? String ?? ""
                    let colorHex = dict["colorHex"] as? String ?? "B2A5BD"
                    let spectrumRaw = dict["spectrumMoodRaw"] as? String ?? "neutral"
                    parsed[emoji] = WatchCustomMoodProfile(
                        emoji: emoji,
                        name: name,
                        colorHex: colorHex,
                        spectrumMoodRaw: spectrumRaw
                    )
                }
                self.customProfiles = parsed
                didUpdateCustom = true
            }

            if didUpdateCustom {
                self.persistCustomMoods()
                WatchNotificationManager.shared.registerNotificationCategories(customEmojis: self.savedCustomEmojis)
            }

            if let reminderEnabled = context["reminderEnabled"] as? Bool {
                let hour = context["reminderHour"] as? Int ?? 20
                let minute = context["reminderMinute"] as? Int ?? 0
                WatchNotificationManager.shared.updateReminderSchedule(
                    enabled: reminderEnabled,
                    hour: hour,
                    minute: minute
                )
            }

            if let rawEntries = context["todayEntries"] as? [[String: Any]] {
                let calendar = Calendar.current
                let today = calendar.startOfDay(for: Date())
                var parsedEntries: [WatchTimelineEntry] = []

                for dict in rawEntries {
                    guard
                        let idStr = dict["id"] as? String,
                        let id = UUID(uuidString: idStr),
                        let interval = dict["date"] as? TimeInterval,
                        let moodRaw = dict["mood"] as? String,
                        let mood = MoodType(rawValue: moodRaw)
                    else { continue }

                    let date = Date(timeIntervalSince1970: interval)
                    guard calendar.isDate(date, inSameDayAs: today) else { continue }

                    let entry = WatchTimelineEntry(
                        id: id,
                        date: date,
                        mood: mood,
                        customEmoji: dict["customEmoji"] as? String,
                        spectrumMood: dict["spectrumMood"] as? String,
                        customMoodName: dict["customMoodName"] as? String,
                        customColorHex: dict["customColorHex"] as? String,
                        note: dict["note"] as? String ?? ""
                    )
                    parsedEntries.append(entry)
                }

                // Merge any locally logged Watch entries from today that might not yet be in iPhone's snapshot
                var mergedById = Dictionary(uniqueKeysWithValues: parsedEntries.map { ($0.id, $0) })
                for local in self.todayEntries where calendar.isDate(local.date, inSameDayAs: today) {
                    if mergedById[local.id] == nil {
                        mergedById[local.id] = local
                    }
                }
                self.persistWatchEntries(Array(mergedById.values))
            }
        }
    }

    // MARK: - WCSessionDelegate

    func requestSyncFromPhone() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        if !session.receivedApplicationContext.isEmpty {
            handleIncomingContext(session.receivedApplicationContext)
        }
        if session.isReachable {
            session.sendMessage(["action": "requestSync"], replyHandler: nil, errorHandler: nil)
        }
    }

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        if let error = error {
            print("❌ Watch WCSession activation error: \(error.localizedDescription)")
            return
        }
        if activationState == .activated {
            requestSyncFromPhone()
        }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.activationState == .activated, session.isReachable {
            requestSyncFromPhone()
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        handleIncomingContext(applicationContext)
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handleIncomingContext(userInfo)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleIncomingContext(message)
    }

    func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        handleIncomingContext(message)
        replyHandler(["status": "ok"])
    }
}

// MARK: - Watch Notification Manager

final class WatchNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = WatchNotificationManager()

    static let dailyReminderIdentifier = "watchDailyMoodReminder"
    static let categoryIdentifier = "MOOD_REMINDER"
    static let customEmojiPrefix = "CUSTOM_EMOJI_"

    private let reminderEnabledKey = "watchReminderEnabled_v1"
    private let reminderHourKey = "watchReminderHour_v1"
    private let reminderMinuteKey = "watchReminderMinute_v1"

    private enum ActionIdentifier: String {
        case logHappy = "LOG_HAPPY"
        case logNeutral = "LOG_NEUTRAL"
        case logSad = "LOG_SAD"
        case logAngry = "LOG_ANGRY"
        case logSleepy = "LOG_SLEEPY"

        var moodType: MoodType {
            switch self {
            case .logHappy: return .happy
            case .logNeutral: return .neutral
            case .logSad: return .sad
            case .logAngry: return .angry
            case .logSleepy: return .sleepy
            }
        }
    }

    private override init() {
        super.init()
    }

    func setup() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let customEmojis = WatchDataManager.shared.moodOptions
            .filter(\.isCustom)
            .map(\.emoji)
        registerNotificationCategories(customEmojis: customEmojis)
        requestAuthorization()
        rescheduleFromSavedPreferences()
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error = error {
                print("⚠️ Watch notification auth error: \(error.localizedDescription)")
            }
        }
    }

    func registerNotificationCategories(customEmojis: [String]) {
        var actions: [UNNotificationAction] = [
            UNNotificationAction(identifier: ActionIdentifier.logHappy.rawValue, title: "😊 Happy", options: []),
            UNNotificationAction(identifier: ActionIdentifier.logNeutral.rawValue, title: "😐 Neutral", options: []),
            UNNotificationAction(identifier: ActionIdentifier.logSad.rawValue, title: "😢 Sad", options: []),
            UNNotificationAction(identifier: ActionIdentifier.logAngry.rawValue, title: "😠 Angry", options: []),
            UNNotificationAction(identifier: ActionIdentifier.logSleepy.rawValue, title: "😴 Sleepy", options: [])
        ]

        let coreEmojis = Set(WatchMoodOption.coreSpectrumOptions.map(\.emoji))
        var seen = Set<String>()
        for emoji in customEmojis where !coreEmojis.contains(emoji) && seen.insert(emoji).inserted {
            actions.append(
                UNNotificationAction(
                    identifier: Self.customEmojiPrefix + emoji,
                    title: emoji,
                    options: []
                )
            )
        }

        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: actions,
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    func updateReminderSchedule(enabled: Bool, hour: Int, minute: Int) {
        let defaults = UserDefaults.standard
        defaults.set(enabled, forKey: reminderEnabledKey)
        defaults.set(hour, forKey: reminderHourKey)
        defaults.set(minute, forKey: reminderMinuteKey)

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.dailyReminderIdentifier])

        guard enabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "How are you feeling?"
        content.body = "Take a moment to log your mood"
        content.sound = .default
        content.categoryIdentifier = Self.categoryIdentifier

        var components = DateComponents()
        components.hour = hour
        components.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(
            identifier: Self.dailyReminderIdentifier,
            content: content,
            trigger: trigger
        )

        center.add(request) { error in
            if let error = error {
                print("⚠️ Watch schedule reminder error: \(error.localizedDescription)")
            }
        }
    }

    private func rescheduleFromSavedPreferences() {
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: reminderEnabledKey)
        guard enabled else { return }
        let hour = defaults.object(forKey: reminderHourKey) as? Int ?? 20
        let minute = defaults.object(forKey: reminderMinuteKey) as? Int ?? 0
        updateReminderSchedule(enabled: true, hour: hour, minute: minute)
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.actionIdentifier

        if identifier.hasPrefix(Self.customEmojiPrefix) {
            let emoji = String(identifier.dropFirst(Self.customEmojiPrefix.count))
            if !emoji.isEmpty {
                DispatchQueue.main.async {
                    let option = WatchDataManager.shared.moodOptions.first(where: { $0.emoji == emoji })
                        ?? WatchMoodOption(
                            id: "custom_\(emoji)",
                            emoji: emoji,
                            name: "Neutral",
                            colorHex: "B2A5BD",
                            spectrumMoodRaw: "neutral",
                            mappedMood: .neutral,
                            isCustom: true,
                            storageCustomEmoji: emoji,
                            clayAssetName: nil
                        )
                    WatchDataManager.shared.logMood(option)
                    completionHandler()
                }
                return
            }
        }

        if let action = ActionIdentifier(rawValue: identifier) {
            let option = WatchMoodOption.spectrumOption(for: action.moodType)
            DispatchQueue.main.async {
                WatchDataManager.shared.logMood(option)
                completionHandler()
            }
            return
        }

        completionHandler()
    }
}

// MARK: - Watch Color Hex Helper

extension Color {
    init(watchHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 178, 165, 189)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
