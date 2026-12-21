//
//  NotificationManager.swift
//  DailyMoodTracker
//
//  Handles notification categories, actions, and delegate callbacks
//  Enables actionable notifications on iPhone and Apple Watch
//

import Foundation
import UserNotifications
import WidgetKit

class NotificationManager: NSObject, ObservableObject {
    static let shared = NotificationManager()

    // Reference to DataManager for saving mood entries from notifications
    private var dataManager: DataManager?
    @Published var shouldOpenWeeklyStory: Bool = false

    // Notification identifiers
    static let dailyReminderIdentifier = "dailyMoodReminder"
    static let weeklyStoryIdentifier = "weeklyMoodStory"
    static let categoryIdentifier = "MOOD_REMINDER"
    static let customEmojiPrefix = "CUSTOM_EMOJI_"
    static let customPrefix = "CUSTOM_"
    static let moodPrefix = "MOOD_"
    static let appGroupID = "group.com.aibymm.moodflex"
    static let entriesKey = "moodEntries"
    private static let customQuickEmojisKey = "notificationCustomQuickEmojis"

    // Action identifiers for each mood type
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

    override init() {
        super.init()
        registerNotificationCategories()
        scheduleWeeklyStoryNotification()
    }

    /// Set the DataManager reference for saving mood entries
    func setDataManager(_ manager: DataManager) {
        self.dataManager = manager
    }

    /// Register notification categories with action buttons
    private func registerNotificationCategories() {
        // Create actions for each mood type
        // Note: Using empty options [] allows actions to work on Apple Watch
        // .foreground would require opening the app, which doesn't work well on Watch
        let happyAction = UNNotificationAction(
            identifier: ActionIdentifier.logHappy.rawValue,
            title: String(localized: "😊 Happy"),
            options: []
        )

        let neutralAction = UNNotificationAction(
            identifier: ActionIdentifier.logNeutral.rawValue,
            title: String(localized: "😐 Neutral"),
            options: []
        )

        let sadAction = UNNotificationAction(
            identifier: ActionIdentifier.logSad.rawValue,
            title: String(localized: "😢 Sad"),
            options: []
        )

        let angryAction = UNNotificationAction(
            identifier: ActionIdentifier.logAngry.rawValue,
            title: String(localized: "😠 Angry"),
            options: []
        )

        let sleepyAction = UNNotificationAction(
            identifier: ActionIdentifier.logSleepy.rawValue,
            title: String(localized: "😴 Sleepy"),
            options: []
        )

        let defaultActions: [UNNotificationAction] = [happyAction, neutralAction, sadAction, angryAction, sleepyAction]
        let recentCustom = UserDefaults.standard.stringArray(forKey: Self.customQuickEmojisKey) ?? []

        var finalActions: [UNNotificationAction] = defaultActions
        for emoji in recentCustom.prefix(2) {
            finalActions.append(
                UNNotificationAction(
                    identifier: Self.customEmojiPrefix + emoji,
                    title: emoji,
                    options: []
                )
            )
        }

        // Create category with 5 core mood actions + up to 2 recent custom emojis
        let moodCategory = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: finalActions,
            intentIdentifiers: [],
            options: [.customDismissAction]
        )

        // Register the category
        UNUserNotificationCenter.current().setNotificationCategories([moodCategory])

        print("✅ Registered notification category with \(finalActions.count) mood actions")
    }

    /// Automatically update notification quick actions with the 5 core moods + up to 2 most recent custom emojis
    func updateRecentCustomEmojis(from entries: [MoodEntry]) {
        let coreEmojis: Set<String> = ["😊", "😐", "😔", "😡", "😴"]
        var recentTwo: [String] = []

        for entry in entries.sorted(by: { $0.date > $1.date }) {
            if let custom = entry.customEmoji,
               !custom.isEmpty,
               !coreEmojis.contains(custom),
               !recentTwo.contains(custom) {
                recentTwo.append(custom)
                if recentTwo.count == 2 { break }
            }
        }

        let currentSaved = UserDefaults.standard.stringArray(forKey: Self.customQuickEmojisKey) ?? []
        if recentTwo != currentSaved {
            UserDefaults.standard.set(recentTwo, forKey: Self.customQuickEmojisKey)
            registerNotificationCategories()
        }
    }

    /// Schedule daily reminder notification with actionable buttons
    func scheduleDailyReminder(at time: Date) {
        // Remove existing notifications first
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.dailyReminderIdentifier]
        )

        // Create notification content
        let content = UNMutableNotificationContent()
        content.title = String(localized: "How are you feeling?")
        content.body = String(localized: "Take a moment to log your mood")
        content.sound = .default
        content.badge = 1
        content.categoryIdentifier = Self.categoryIdentifier // Enable action buttons

        // Create trigger from the provided time
        let calendar = Calendar.current
        let components = calendar.dateComponents([.hour, .minute], from: time)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)

        // Create request
        let request = UNNotificationRequest(
            identifier: Self.dailyReminderIdentifier,
            content: content,
            trigger: trigger
        )

        // Schedule notification
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("❌ Error scheduling notification: \(error.localizedDescription)")
            } else {
                print("✅ Daily reminder scheduled with actionable buttons")
                if let hour = components.hour, let minute = components.minute {
                    print("   Time: \(String(format: "%02d:%02d", hour, minute))")
                }
            }
        }
    }

    /// Cancel daily reminder
    func cancelDailyReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.dailyReminderIdentifier]
        )
        print("✅ Daily reminder cancelled")
    }

    /// Send a test notification immediately (5 seconds delay)
    func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Test: How are you feeling?")
        content.body = String(localized: "Tap a mood button to test the feature")
        content.sound = .default
        content.badge = 1
        content.categoryIdentifier = Self.categoryIdentifier // Enable action buttons

        // Trigger in 5 seconds
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)

        let request = UNNotificationRequest(
            identifier: "testNotification",
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("❌ Error sending test notification: \(error.localizedDescription)")
            } else {
                print("✅ Test notification will appear in 5 seconds")
                print("   Check your Apple Watch and iPhone")
            }
        }
    }

    /// Schedule recurring Sunday 8:00 PM notification for Weekly Mood Story
    func scheduleWeeklyStoryNotification() {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "✨ Your Weekly Mood Story is Ready")
        content.body = String(localized: "Tap to replay your week's moods and discover your top pattern.")
        content.sound = .default

        var dateComponents = DateComponents()
        dateComponents.weekday = 1 // Sunday
        dateComponents.hour = 20
        dateComponents.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: Self.weeklyStoryIdentifier,
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }

    #if DEBUG
    func sendTestWeeklyStoryNotification() {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "✨ Your Weekly Mood Story is Ready")
        content.body = String(localized: "Tap to watch your week's emoji replay!")
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(
            identifier: Self.weeklyStoryIdentifier,
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }
    #endif
}

// MARK: - UNUserNotificationCenterDelegate
extension NotificationManager: UNUserNotificationCenterDelegate {

    /// Handle notification when app is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show notification even when app is in foreground
        completionHandler([.banner, .sound, .badge])
    }

    /// Persist a mood entry directly to shared UserDefaults when DataManager is unavailable (locked-phone/background wake)
    static func persistBackgroundEntry(
        _ entry: MoodEntry,
        defaults: UserDefaults? = UserDefaults(suiteName: appGroupID)
    ) {
        guard let defaults = defaults else {
            print("❌ Background save failed: UserDefaults unavailable")
            return
        }

        var entries: [MoodEntry] = []
        if let existingData = defaults.data(forKey: entriesKey),
           let decoded = try? JSONDecoder().decode([MoodEntry].self, from: existingData) {
            entries = decoded
        }

        entries.insert(entry, at: 0)

        do {
            let encoded = try JSONEncoder().encode(entries)
            defaults.set(encoded, forKey: entriesKey)
            defaults.synchronize()
            WidgetCenter.shared.reloadAllTimelines()
            print("✅ Background mood entry persisted (\(entries.count) total)")
        } catch {
            print("❌ Background save encode failed: \(error.localizedDescription)")
        }
    }

    /// Handle a mood notification action identifier, saving via DataManager if active or directly to UserDefaults if nil.
    /// Returns true if the identifier was recognized and handled.
    @discardableResult
    func handleMoodActionIdentifier(
        _ actionIdentifier: String,
        defaults: UserDefaults? = UserDefaults(suiteName: NotificationManager.appGroupID),
        completion: (() -> Void)? = nil
    ) -> Bool {
        let watchNote = String(localized: "Logged from Apple Watch")

        // 1. Custom emoji action (supports both CUSTOM_EMOJI_<emoji> and CUSTOM_<emoji>)
        let customEmoji: String?
        if actionIdentifier.hasPrefix(Self.customEmojiPrefix) {
            customEmoji = String(actionIdentifier.dropFirst(Self.customEmojiPrefix.count))
        } else if actionIdentifier.hasPrefix(Self.customPrefix) {
            customEmoji = String(actionIdentifier.dropFirst(Self.customPrefix.count))
        } else {
            customEmoji = nil
        }

        if let emoji = customEmoji, !emoji.isEmpty {
            let profile = MoodThemeManager.shared.profile(forCustomEmoji: emoji)
            let customName = profile.name.isEmpty ? nil : profile.name
            if let manager = dataManager {
                let saveBlock = {
                    manager.addEntry(
                        mood: profile.baseMood,
                        customEmoji: emoji,
                        spectrumMood: profile.baseSpectrumMood.rawValue,
                        customMoodName: customName,
                        customColorHex: profile.colorHex,
                        customShape: profile.shapeType.rawValue,
                        note: watchNote
                    )
                    completion?()
                }
                if Thread.isMainThread {
                    saveBlock()
                } else {
                    DispatchQueue.main.async(execute: saveBlock)
                }
            } else {
                let entry = MoodEntry(
                    mood: profile.baseMood,
                    customEmoji: emoji,
                    spectrumMood: profile.baseSpectrumMood.rawValue,
                    customMoodName: customName,
                    customColorHex: profile.colorHex,
                    customShape: profile.shapeType.rawValue,
                    note: watchNote
                )
                Self.persistBackgroundEntry(entry, defaults: defaults)
                completion?()
            }
            return true
        }

        // 2. Core mood action (supports both LOG_<MOOD> and MOOD_<raw>)
        let resolvedMood: MoodType?
        if let action = ActionIdentifier(rawValue: actionIdentifier) {
            resolvedMood = action.moodType
        } else if actionIdentifier.hasPrefix(Self.moodPrefix) {
            let raw = String(actionIdentifier.dropFirst(Self.moodPrefix.count)).lowercased()
            resolvedMood = MoodType(rawValue: raw)
        } else {
            resolvedMood = nil
        }

        if let mood = resolvedMood {
            let spectrumRaw = SpectrumMoodCategory.fromLegacyV1(mood).rawValue
            if let manager = dataManager {
                let saveBlock = {
                    manager.addEntry(
                        mood: mood,
                        spectrumMood: spectrumRaw,
                        note: watchNote
                    )
                    completion?()
                }
                if Thread.isMainThread {
                    saveBlock()
                } else {
                    DispatchQueue.main.async(execute: saveBlock)
                }
            } else {
                let entry = MoodEntry(
                    mood: mood,
                    spectrumMood: spectrumRaw,
                    note: watchNote
                )
                Self.persistBackgroundEntry(entry, defaults: defaults)
                completion?()
            }
            return true
        }

        completion?()
        return false
    }

    /// Handle notification tap or action button tap
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let actionIdentifier = response.actionIdentifier

        print("📲 Notification action received: \(actionIdentifier)")

        // Check if it's a mood action (not default tap)
        if actionIdentifier != UNNotificationDefaultActionIdentifier,
           actionIdentifier != UNNotificationDismissActionIdentifier {
            center.setBadgeCount(0) { _ in }
            handleMoodActionIdentifier(actionIdentifier) {
                completionHandler()
            }
            return
        } else if actionIdentifier == UNNotificationDefaultActionIdentifier {
            // User tapped the notification itself (not an action button)
            print("ℹ️ User tapped notification (opening app)")
            if response.notification.request.identifier == Self.weeklyStoryIdentifier {
                DispatchQueue.main.async {
                    self.shouldOpenWeeklyStory = true
                }
            }
        }

        completionHandler()
    }
}
