//
//  DataManager_Updated.swift
//  DailyMoodTracker
//
//  ⚠️ REPLACE YOUR EXISTING DataManager.swift WITH THIS FILE
//
//  Updated DataManager that uses App Groups to share data with widgets
//  Handles data persistence using shared UserDefaults
//  Supports multiple mood entries per day
//

import Foundation
import Security

// MARK: - App Group Configuration
private let appGroupID = "group.com.aibymm.moodflex"

/// Stores photo and voice attachment files on disk instead of bloating UserDefaults
enum MediaStorage {
    private static var mediaDirectory: URL {
        let baseURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = baseURL.appendingPathComponent("MoodMedia", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func save(data: Data, prefix: String, fileExtension: String) -> String? {
        let fileName = "\(prefix)_\(UUID().uuidString).\(fileExtension)"
        let url = mediaDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            return fileName
        } catch {
            print("❌ MediaStorage save failed: \(error.localizedDescription)")
            return nil
        }
    }

    static func save(data: Data, fileName: String) {
        let url = mediaDirectory.appendingPathComponent(fileName)
        try? data.write(to: url, options: .atomic)
    }

    static func exists(fileName: String) -> Bool {
        let url = mediaDirectory.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func load(fileName: String) -> Data? {
        let url = mediaDirectory.appendingPathComponent(fileName)
        return try? Data(contentsOf: url)
    }

    static func delete(fileName: String) {
        let url = mediaDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }
}

class DataManager: ObservableObject {
    private let entriesKey = "moodEntries"
    @Published var entries: [MoodEntry] = []
    @Published var syncStatusText: String = L10n.string( "Connecting...")
    @Published var isSyncing: Bool = false
    private var pendingDeletedIds: Set<UUID> = []
    private var pendingUpsertIds: Set<UUID> = []
    private var pendingDeleteAllCutoff: Date? = nil
    private var mutationVersions: [UUID: Int] = [:]
    private var needsAnotherSync: Bool = false
    private var syncTask: Task<Void, Never>? = nil

    private let pendingDeletedIdsKey = "moodflexPendingDeletedEntryIds"
    private let pendingUpsertIdsKey = "moodflexPendingUpsertEntryIds"
    private let pendingDeleteAllCutoffKey = "moodflexPendingDeleteAllCutoff"
    private let hasCompletedInitialCloudPushKey = "moodflexHasCompletedInitialCloudPush"

    // Use shared UserDefaults for App Group
    private let sharedDefaults: UserDefaults?
    private let standardDefaults: UserDefaults
    private let cloudClient: CloudSyncClient
    private let autoCloudSyncEnabled: Bool

    init(
        sharedDefaults: UserDefaults? = UserDefaults(suiteName: appGroupID),
        standardDefaults: UserDefaults = .standard,
        enableCloudSync: Bool = true,
        cloudClient: CloudSyncClient = CloudSyncService.shared
    ) {
        // Initialize with App Group UserDefaults
        self.sharedDefaults = sharedDefaults
        self.standardDefaults = standardDefaults
        self.autoCloudSyncEnabled = enableCloudSync
        self.cloudClient = cloudClient

        if sharedDefaults == nil {
            print("⚠️ WARNING: Could not initialize App Group UserDefaults!")
            print("⚠️ Make sure '\(appGroupID)' is enabled in App Groups capability")
        }

        loadSyncState()
        loadEntries()
        print("📊 DataManager initialized with \(entries.count) entries")

        // Sync existing local data to Cloudflare D1/R2 & pull any cloud entries
        if enableCloudSync {
            syncWithCloud()
        }
    }

    /// Load all mood entries from shared UserDefaults
    func loadEntries() {
        print("📂 Loading entries from shared UserDefaults...")

        guard let sharedDefaults = sharedDefaults else {
            print("❌ Shared UserDefaults not available")
            entries = []
            return
        }

        guard let data = sharedDefaults.data(forKey: entriesKey) else {
            print("⚠️ No data found in shared UserDefaults")

            // Try to migrate from old UserDefaults if exists
            migrateFromOldUserDefaults()
            return
        }

        print("📦 Found data: \(data.count) bytes")

        do {
            let decoder = JSONDecoder()
            var loaded = try decoder.decode([MoodEntry].self, from: data)
            // Sort by date, newest first
            loaded.sort { $0.date > $1.date }

            // Migrate any legacy inline photo/audio blobs to MediaStorage files
            var didMigrateMedia = false
            loaded = loaded.map { entry in
                var photoFile = entry.photoFileName
                var audioFile = entry.audioFileName
                var migratedThisEntry = false

                if photoFile == nil, let inlinePhoto = entry.photoData {
                    if let saved = MediaStorage.save(data: inlinePhoto, prefix: "photo", fileExtension: "jpg") {
                        photoFile = saved
                        migratedThisEntry = true
                    }
                }
                if audioFile == nil, let inlineAudio = entry.audioData {
                    if let saved = MediaStorage.save(data: inlineAudio, prefix: "audio", fileExtension: "m4a") {
                        audioFile = saved
                        migratedThisEntry = true
                    }
                }

                if migratedThisEntry {
                    didMigrateMedia = true
                    return MoodEntry(
                        id: entry.id,
                        date: entry.date,
                        mood: entry.mood,
                        customEmoji: entry.customEmoji,
                        spectrumMood: entry.spectrumMood,
                        customMoodName: entry.customMoodName,
                        customColorHex: entry.customColorHex,
                        customShape: entry.customShape,
                        note: entry.note,
                        tags: entry.tags,
                        photoFileName: photoFile,
                        audioFileName: audioFile,
                        photoData: nil,
                        audioData: nil,
                        audioDuration: entry.audioDuration
                    )
                }
                return entry
            }

            entries = loaded.filter { !pendingDeletedIds.contains($0.id) }
            if didMigrateMedia {
                saveEntries()
                print("🧹 Migrated legacy inline media to MediaStorage")
            }

            print("✅ Successfully loaded \(entries.count) entries")

            // Debug: Print loaded entries
            for (index, entry) in entries.prefix(3).enumerated() {
                print("  Entry \(index + 1): \(entry.mood.name) at \(entry.formattedTime)")
            }
        } catch {
            print("❌ Error loading entries: \(error)")
            print("🧹 Clearing corrupted data from shared UserDefaults...")

            // Clear the corrupted data to start fresh
            sharedDefaults.removeObject(forKey: entriesKey)
            sharedDefaults.synchronize()

            entries = []
            print("✅ Shared UserDefaults cleared. Ready for fresh data.")
        }
    }

    /// Migrate data from old UserDefaults to App Group UserDefaults
    private func migrateFromOldUserDefaults() {
        print("🔄 Attempting to migrate data from old UserDefaults...")

        guard let oldData = standardDefaults.data(forKey: entriesKey) else {
            print("ℹ️ No old data to migrate")
            entries = []
            return
        }

        print("📦 Found old data: \(oldData.count) bytes - migrating...")

        do {
            let decoder = JSONDecoder()
            let oldEntries = try decoder.decode([MoodEntry].self, from: oldData)

            // Save to new shared UserDefaults
            entries = oldEntries
            saveEntries()

            print("✅ Successfully migrated \(entries.count) entries to App Group")
            print("🧹 Cleaning up old UserDefaults...")

            // Optional: Remove from old UserDefaults after successful migration
            // UserDefaults.standard.removeObject(forKey: entriesKey)
            // UserDefaults.standard.synchronize()
        } catch {
            print("❌ Error migrating data: \(error)")
            entries = []
        }
    }

    /// Save all mood entries to shared UserDefaults and update widgets
    private func saveEntries() {
        guard let sharedDefaults = sharedDefaults else {
            print("❌ Cannot save: Shared UserDefaults not available")
            return
        }

        print("💾 Saving \(entries.count) entries to shared UserDefaults...")

        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(entries)
            sharedDefaults.set(data, forKey: entriesKey)

            // Force synchronize to ensure data is written immediately
            let success = sharedDefaults.synchronize()
            WeeklyStoryArchiveStore.shared.reconcile(with: entries)
            WatchConnectivityManager.shared.syncContextToWatch()

            if success {
                print("✅ Successfully saved \(entries.count) entries (\(data.count) bytes)")

                // Immediate verification - read back to confirm
                if let verifyData = sharedDefaults.data(forKey: entriesKey) {
                    print("🔍 Verification: Data found in shared UserDefaults (\(verifyData.count) bytes)")

                    do {
                        let decoder = JSONDecoder()
                        let verifyEntries = try decoder.decode([MoodEntry].self, from: verifyData)
                        print("✅ Verification: Successfully decoded \(verifyEntries.count) entries")
                    } catch {
                        print("❌ Verification failed: \(error)")
                    }
                } else {
                    print("❌ Verification failed: No data found after save!")
                }

                // Widget support removed - no need to reload timelines
                print("✅ Entries saved successfully")
            } else {
                print("⚠️ synchronize() returned false")
            }
        } catch {
            print("❌ Error saving entries: \(error)")
        }
    }

    /// Add a new mood entry (allows multiple entries per day)
    func addEntry(
        mood: MoodType,
        customEmoji: String? = nil,
        spectrumMood: String? = nil,
        customMoodName: String? = nil,
        customColorHex: String? = nil,
        customShape: String? = nil,
        note: String,
        tags: [MoodTag] = [],
        photoData: Data? = nil,
        audioData: Data? = nil,
        audioDuration: TimeInterval? = nil
    ) {
        let photoFileName = photoData.flatMap { data in
            let ext = data.isGIF ? "gif" : "jpg"
            return MediaStorage.save(data: data, prefix: "photo", fileExtension: ext)
        }
        let audioFileName = audioData.flatMap {
            MediaStorage.save(data: $0, prefix: "audio", fileExtension: "m4a")
        }

        let newEntry = MoodEntry(
            mood: mood,
            customEmoji: customEmoji,
            spectrumMood: spectrumMood,
            customMoodName: customMoodName,
            customColorHex: customColorHex,
            customShape: customShape,
            note: note,
            tags: tags,
            photoFileName: photoFileName,
            audioFileName: audioFileName,
            photoData: photoFileName == nil ? photoData : nil,
            audioData: audioFileName == nil ? audioData : nil,
            audioDuration: audioDuration
        )
        entries.insert(newEntry, at: 0) // Add to beginning (newest first)
        saveEntries()
        markUpsertPending(for: newEntry.id)
        if autoCloudSyncEnabled {
            syncWithCloud()
        }

        print("➕ Added new entry: \(mood.name)")
        if let photoData = photoData {
            print("📷 Entry includes photo (\(photoData.count) bytes)")
        }
        if let audioData = audioData {
            print("🎤 Entry includes audio (\(audioData.count) bytes, \(audioDuration ?? 0)s)")
        }
    }

    /// Add a pre-constructed mood entry if an entry with the same ID does not already exist
    func addEntryIfMissing(_ entry: MoodEntry) {
        guard !entries.contains(where: { $0.id == entry.id }) else { return }
        entries.insert(entry, at: 0)
        entries.sort { $0.date > $1.date }
        saveEntries()
        markUpsertPending(for: entry.id)
        if autoCloudSyncEnabled {
            syncWithCloud()
        }
    }

    /// Update an existing mood entry's mood, note, and tags while preserving attachments and timestamp
    func updateEntry(
        _ entry: MoodEntry,
        mood: MoodType,
        customEmoji: String? = nil,
        spectrumMood: String? = nil,
        customMoodName: String? = nil,
        customColorHex: String? = nil,
        customShape: String? = nil,
        clearCustomFields: Bool = false,
        note: String,
        tags: [MoodTag]
    ) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        let resolvedSpectrum: String? = {
            if clearCustomFields {
                return spectrumMood ?? SpectrumMoodCategory.fromLegacyV1(mood).rawValue
            }
            if let spectrumMood { return spectrumMood }
            if mood == entry.mood { return entry.spectrumMood }
            return SpectrumMoodCategory.fromLegacyV1(mood).rawValue
        }()
        entries[index] = MoodEntry(
            id: entry.id,
            date: entry.date,
            mood: mood,
            customEmoji: clearCustomFields ? customEmoji : (customEmoji ?? entry.customEmoji),
            spectrumMood: resolvedSpectrum,
            customMoodName: clearCustomFields ? customMoodName : (customMoodName ?? entry.customMoodName),
            customColorHex: clearCustomFields ? customColorHex : (customColorHex ?? entry.customColorHex),
            customShape: clearCustomFields ? customShape : (customShape ?? entry.customShape),
            note: note,
            tags: tags,
            photoFileName: entry.photoFileName,
            audioFileName: entry.audioFileName,
            photoData: entry.photoData,
            audioData: entry.audioData,
            audioDuration: entry.audioDuration
        )
        let updated = entries[index]
        saveEntries()
        markUpsertPending(for: updated.id)
        print("✏️ Updated entry: \(mood.name)")

        if autoCloudSyncEnabled {
            syncWithCloud()
        }
    }

    /// Get all entries for today
    func getEntriesToday() -> [MoodEntry] {
        let today = Calendar.current.startOfDay(for: Date())
        return entries.filter { Calendar.current.isDate($0.date, inSameDayAs: today) }
            .sorted { $0.date > $1.date } // Most recent first
    }

    /// Get all entries for a specific date
    func getEntries(for date: Date) -> [MoodEntry] {
        return entries.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date > $1.date } // Most recent first
    }

    /// Check if any entries exist for today
    func hasEntriesToday() -> Bool {
        let today = Calendar.current.startOfDay(for: Date())
        return entries.contains { Calendar.current.isDate($0.date, inSameDayAs: today) }
    }

    /// Delete an entry and clean up any stored media files
    func deleteEntry(_ entry: MoodEntry) {
        if let photoFile = entry.photoFileName {
            MediaStorage.delete(fileName: photoFile)
        }
        if let audioFile = entry.audioFileName {
            MediaStorage.delete(fileName: audioFile)
        }
        entries.removeAll { $0.id == entry.id }
        saveEntries()
        markDeletePending(for: entry.id)

        print("🗑️ Deleted entry: \(entry.mood.name)")

        if autoCloudSyncEnabled {
            syncWithCloud()
        }
    }

    /// Delete all local mood entries, media attachments, and persisted defaults across App Group & standard storage.
    func deleteAllEntries(now: Date = Date()) {
        let deletedIDs = entries.map(\.id)
        for entry in entries {
            if let photoFile = entry.photoFileName {
                MediaStorage.delete(fileName: photoFile)
            }
            if let audioFile = entry.audioFileName {
                MediaStorage.delete(fileName: audioFile)
            }
        }
        for id in deletedIDs {
            pendingDeletedIds.insert(id)
            mutationVersions[id, default: 0] += 1
        }
        pendingUpsertIds.removeAll()
        pendingDeleteAllCutoff = now
        persistSyncState()

        entries = []
        sharedDefaults?.removeObject(forKey: entriesKey)
        sharedDefaults?.synchronize()
        standardDefaults.removeObject(forKey: entriesKey)
        standardDefaults.synchronize()
        WeeklyStoryArchiveStore.shared.reconcile(with: [])
        WatchConnectivityManager.shared.syncContextToWatch()

        if autoCloudSyncEnabled {
            syncWithCloud()
        }
    }

    private func loadSyncState() {
        let deletedStrings = standardDefaults.stringArray(forKey: pendingDeletedIdsKey) ?? []
        pendingDeletedIds = Set(deletedStrings.compactMap { UUID(uuidString: $0) })

        let upsertStrings = standardDefaults.stringArray(forKey: pendingUpsertIdsKey) ?? []
        pendingUpsertIds = Set(upsertStrings.compactMap { UUID(uuidString: $0) })

        if standardDefaults.object(forKey: pendingDeleteAllCutoffKey) != nil {
            let interval = standardDefaults.double(forKey: pendingDeleteAllCutoffKey)
            pendingDeleteAllCutoff = Date(timeIntervalSinceReferenceDate: interval)
        } else {
            pendingDeleteAllCutoff = nil
        }
    }

    private func persistSyncState() {
        standardDefaults.set(pendingDeletedIds.map(\.uuidString), forKey: pendingDeletedIdsKey)
        standardDefaults.set(pendingUpsertIds.map(\.uuidString), forKey: pendingUpsertIdsKey)
        if let cutoff = pendingDeleteAllCutoff {
            standardDefaults.set(cutoff.timeIntervalSinceReferenceDate, forKey: pendingDeleteAllCutoffKey)
        } else {
            standardDefaults.removeObject(forKey: pendingDeleteAllCutoffKey)
        }
    }

    private func markUpsertPending(for id: UUID) {
        pendingDeletedIds.remove(id)
        pendingUpsertIds.insert(id)
        mutationVersions[id, default: 0] += 1
        persistSyncState()
    }

    private func markDeletePending(for id: UUID) {
        pendingUpsertIds.remove(id)
        pendingDeletedIds.insert(id)
        mutationVersions[id, default: 0] += 1
        persistSyncState()
    }

    /// Two-way local-first sync with Cloudflare D1 + R2 (preserves all existing user data)
    func syncWithCloud() {
        if isSyncing {
            needsAnotherSync = true
            return
        }
        syncTask = Task { @MainActor [weak self] in
            await self?.performSyncNow()
        }
    }

    @MainActor
    func performSyncNow() async {
        if isSyncing {
            needsAnotherSync = true
            return
        }
        isSyncing = true
        syncStatusText = L10n.string( "Syncing...")
        defer { isSyncing = false }

        repeat {
            needsAnotherSync = false

            // 1. Flush persistent delete tombstones first so deleted items cannot resurrect
            if !pendingDeletedIds.isEmpty {
                for id in Array(pendingDeletedIds) {
                    if await cloudClient.deleteRemoteEntry(id: id) {
                        pendingDeletedIds.remove(id)
                    }
                }
                persistSyncState()
            }

            // 2. Push local entries (full snapshot on initial sync, dirty entries thereafter)
            let hasInitialPush = standardDefaults.bool(forKey: hasCompletedInitialCloudPushKey)
            let localToPush = self.entries.filter { entry in
                guard !pendingDeletedIds.contains(entry.id) else { return false }
                return !hasInitialPush || pendingUpsertIds.contains(entry.id)
            }
            let versionSnapshot = Dictionary(
                uniqueKeysWithValues: localToPush.map { ($0.id, mutationVersions[$0.id, default: 0]) }
            )
            var pushOk = true
            if !localToPush.isEmpty {
                pushOk = await cloudClient.pushEntries(localToPush)
                if pushOk {
                    for entry in localToPush {
                        let currentVersion = mutationVersions[entry.id, default: 0]
                        if currentVersion == versionSnapshot[entry.id, default: 0] {
                            pendingUpsertIds.remove(entry.id)
                        }
                    }
                    standardDefaults.set(true, forKey: hasCompletedInitialCloudPushKey)
                    persistSyncState()
                }
            } else if !hasInitialPush {
                standardDefaults.set(true, forKey: hasCompletedInitialCloudPushKey)
            }

            // 3. Sync user profile
            await cloudClient.syncProfile()

            // 4. Pull remote entries and merge safely
            if let remoteEntries = await cloudClient.pullEntries() {
                let currentLocalIDs = Set(self.entries.map(\.id))

                // If Delete All Data occurred while offline, purge pre-cutoff remote entries
                // without touching any new entries created after Delete All Data.
                let cutoffForThisPull = pendingDeleteAllCutoff
                var cutoffDeletedIds: Set<UUID> = []
                if let cutoff = cutoffForThisPull {
                    var allCutoffDeletesSucceeded = true
                    for remote in remoteEntries where remote.date <= cutoff && !currentLocalIDs.contains(remote.id) {
                        let deleted = await cloudClient.deleteRemoteEntry(id: remote.id)
                        if deleted {
                            cutoffDeletedIds.insert(remote.id)
                        } else {
                            allCutoffDeletesSucceeded = false
                        }
                    }
                    if allCutoffDeletesSucceeded && pendingDeletedIds.isEmpty {
                        pendingDeleteAllCutoff = nil
                        persistSyncState()
                    }
                }

                let filteredRemote = remoteEntries.filter { remote in
                    if pendingDeletedIds.contains(remote.id) || cutoffDeletedIds.contains(remote.id) { return false }
                    if let cutoffForThisPull, remote.date <= cutoffForThisPull && !currentLocalIDs.contains(remote.id) {
                        return false
                    }
                    return true
                }

                var remoteMap: [UUID: MoodEntry] = [:]
                for remote in filteredRemote {
                    remoteMap[remote.id] = remote
                }

                var mergedById: [UUID: MoodEntry] = [:]
                let currentLocal = self.entries.filter { !pendingDeletedIds.contains($0.id) }

                for local in currentLocal {
                    if !pushOk || pendingUpsertIds.contains(local.id) {
                        mergedById[local.id] = local
                    } else if let remote = remoteMap[local.id] {
                        let remoteIsV2 = remote.spectrumMood != nil
                        mergedById[local.id] = MoodEntry(
                            id: local.id,
                            date: remote.date,
                            mood: remote.mood,
                            customEmoji: remoteIsV2 ? remote.customEmoji : (remote.customEmoji ?? local.customEmoji),
                            spectrumMood: remoteIsV2 ? remote.spectrumMood : (remote.spectrumMood ?? local.spectrumMood),
                            customMoodName: remoteIsV2 ? remote.customMoodName : (remote.customMoodName ?? local.customMoodName),
                            customColorHex: remoteIsV2 ? remote.customColorHex : (remote.customColorHex ?? local.customColorHex),
                            customShape: remoteIsV2 ? remote.customShape : (remote.customShape ?? local.customShape),
                            note: remote.note,
                            tags: remote.tags.isEmpty && !local.tags.isEmpty ? local.tags : remote.tags,
                            photoFileName: remote.photoFileName ?? local.photoFileName,
                            audioFileName: remote.audioFileName ?? local.audioFileName,
                            photoData: local.photoData,
                            audioData: local.audioData,
                            audioDuration: remote.audioDuration ?? local.audioDuration
                        )
                    } else {
                        mergedById[local.id] = local
                    }
                }

                for remote in filteredRemote where mergedById[remote.id] == nil {
                    mergedById[remote.id] = remote
                }

                self.entries = mergedById.values.sorted { $0.date > $1.date }
                self.saveEntries()
                self.syncStatusText = pushOk
                    ? L10n.string("Synced • \(self.entries.count) entries")
                    : L10n.string("Saved locally (offline)")
            } else {
                self.syncStatusText = L10n.string("Saved locally (offline)")
            }
        } while needsAnotherSync
    }

    /// Total lifetime check-ins
    var totalLifetimeCheckIns: Int {
        entries.count
    }

    /// Total unique calendar days logged across all entries
    var totalDaysLogged: Int {
        let calendar = Calendar.current
        return Set(entries.map { calendar.startOfDay(for: $0.date) }).count
    }

    /// Current consecutive-day logging streak
    var currentStreak: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let hasToday = entries.contains { calendar.isDate($0.date, inSameDayAs: today) }
        guard var checkDate = hasToday ? today : calendar.date(byAdding: .day, value: -1, to: today) else {
            return 0
        }
        var streak = 0
        while entries.contains(where: { calendar.isDate($0.date, inSameDayAs: checkDate) }) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
            checkDate = prev
        }
        return streak
    }

    /// Longest consecutive-day logging streak across all entries
    var longestStreak: Int {
        guard !entries.isEmpty else { return 0 }
        let calendar = Calendar.current
        let uniqueDays = Set(entries.map { calendar.startOfDay(for: $0.date) }).sorted()
        guard !uniqueDays.isEmpty else { return 0 }

        var best = 1
        var run = 1
        for i in 1..<uniqueDays.count {
            if let nextDay = calendar.date(byAdding: .day, value: 1, to: uniqueDays[i - 1]),
               calendar.isDate(uniqueDays[i], inSameDayAs: nextDay) {
                run += 1
                best = max(best, run)
            } else {
                run = 1
            }
        }
        return best
    }

    /// Consistency & participation milestones (never rewards specific emotional states)
    func personalMilestones(effectiveStreak: Int? = nil) -> [PersonalMilestone] {
        let best = max(longestStreak, effectiveStreak ?? 0)
        let photoCount = entries.filter { $0.hasPhoto }.count
        let audioCount = entries.filter { $0.hasAudio }.count
        let taggedCount = entries.filter { !$0.tags.isEmpty }.count
        return [
            PersonalMilestone(
                id: "first_log",
                emoji: "🌱",
                title: L10n.string( "First Log"),
                unlocked: !entries.isEmpty,
                detail: entries.isEmpty
                    ? L10n.string( "Log your first mood on Home to unlock.")
                    : L10n.string( "\(entries.count) lifetime check-ins recorded.")
            ),
            PersonalMilestone(
                id: "streak_3",
                emoji: "🔥",
                title: L10n.string( "3-Day Streak"),
                unlocked: best >= 3,
                detail: best >= 3
                    ? L10n.string( "Unlocked! Best streak: \(best) days.")
                    : L10n.string( "Log 3 days in a row (\(best)/3 days).")
            ),
            PersonalMilestone(
                id: "streak_7",
                emoji: "🏆",
                title: L10n.string( "7-Day Streak"),
                unlocked: best >= 7,
                detail: best >= 7
                    ? L10n.string( "Unlocked! Full 7-day habit streak.")
                    : L10n.string( "Log 7 days in a row (\(best)/7 days).")
            ),
            PersonalMilestone(
                id: "streak_21",
                emoji: "🌳",
                title: L10n.string( "21-Day Master"),
                unlocked: best >= 21,
                detail: best >= 21
                    ? L10n.string( "Unlocked! 21-Day Habit Master.")
                    : L10n.string( "Log 21 days in a row (\(best)/21 days).")
            ),
            PersonalMilestone(
                id: "memory_snap",
                emoji: "📷",
                title: L10n.string( "Memory Snap"),
                unlocked: photoCount > 0,
                detail: photoCount > 0
                    ? L10n.string( "\(photoCount) photo/GIF memories saved.")
                    : L10n.string( "Attach a photo or GIF to any entry.")
            ),
            PersonalMilestone(
                id: "voice_note",
                emoji: "🎤",
                title: L10n.string( "Voice Note"),
                unlocked: audioCount > 0,
                detail: audioCount > 0
                    ? L10n.string( "\(audioCount) voice notes recorded.")
                    : L10n.string( "Record a voice note with any entry.")
            ),
            PersonalMilestone(
                id: "tag_explorer",
                emoji: "🏷️",
                title: L10n.string( "Tag Explorer"),
                unlocked: taggedCount > 0,
                detail: taggedCount > 0
                    ? L10n.string( "\(taggedCount) entries tagged with activities.")
                    : L10n.string( "Add an activity tag to any entry.")
            )
        ]
    }

    #if DEBUG
    /// Seeds realistic sample entries across the past 6 months + 1 year ago for testing Calendar, Search, Memories & Insights
    func seedMultiMonthSampleData() {
        let calendar = Calendar.current
        let now = Date()
        let sampleNotes: [(MoodType, String, [MoodTag])] = [
            (.happy, "Morning run felt amazing", [.exercise, .outdoors]),
            (.neutral, "Quiet afternoon with coffee", [.coffee, .work]),
            (.happy, "Dinner with family", [.family]),
            (.sad, "Long stressful day at work", [.work]),
            (.sleepy, "Stayed up too late reading", [.sleep, .relax]),
            (.angry, "Traffic was terrible today", [.work]),
            (.happy, "Great catch-up with friends", [.friends, .music])
        ]

        var newEntries: [MoodEntry] = []
        // Seed 3-4 entries per month for the past 6 months + 1 year ago
        let dayOffsets = [1, 2, 3, 7, 14, 21, 32, 45, 62, 78, 95, 112, 130, 152, 175, 365]
        for (idx, offset) in dayOffsets.enumerated() {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let sample = sampleNotes[idx % sampleNotes.count]
            newEntries.append(MoodEntry(
                date: date,
                mood: sample.0,
                note: sample.1,
                tags: sample.2
            ))
        }

        entries.append(contentsOf: newEntries)
        entries.sort { $0.date > $1.date }
        saveEntries()
        for entry in newEntries {
            markUpsertPending(for: entry.id)
        }
        if autoCloudSyncEnabled {
            syncWithCloud()
        }
    }
    #endif

    /// Generate a CSV export file in the temporary directory
    func exportCSVURL() -> URL? {
        var csv = "Date,Time,Mood,Category,Tags,Note\n"
        let isoDate = DateFormatter()
        isoDate.dateFormat = "yyyy-MM-dd"
        let isoTime = DateFormatter()
        isoTime.dateFormat = "HH:mm"

        for entry in entries.sorted(by: { $0.date > $1.date }) {
            let dateStr = isoDate.string(from: entry.date)
            let timeStr = isoTime.string(from: entry.date)
            let resolved = entry.resolvedMood
            let tagsStr = entry.tags.map(\.name).joined(separator: "; ")
            csv += "\(dateStr),\(timeStr),\(csvEscape(resolved.displayName)),\(csvEscape(resolved.spectrumCategory.displayName)),\(csvEscape(tagsStr)),\(csvEscape(entry.note))\n"
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MoodFlex_Export.csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            print("❌ CSV export failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func csvEscape(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}

// MARK: - Cloudflare Backend Sync Service (Workers + D1 + R2)
protocol CloudSyncClient {
    func pushEntries(_ entries: [MoodEntry]) async -> Bool
    func pullEntries() async -> [MoodEntry]?
    func deleteRemoteEntry(id: UUID) async -> Bool
    func syncProfile() async
}

final class CloudSyncService: CloudSyncClient {
    static let shared = CloudSyncService()

    private let baseURL = "https://moodflex-api.outfitstyle-api.workers.dev"
    private let appKey = "mf_prod_2026_v2"
    private let keychainAccount = "moodflex.syncUserId"
    private let defaultsKey = "moodflexSyncUserId"

    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private let fallbackISOFormatter = ISO8601DateFormatter()

    private init() {}

    /// Persistent per-user Sync ID stored in Keychain (survives app updates & reinstalls)
    var syncUserId: String {
        get {
            if let fromKeychain = readKeychainSyncId(), !fromKeychain.isEmpty {
                UserDefaults.standard.set(fromKeychain, forKey: defaultsKey)
                return fromKeychain
            }
            if let fromDefaults = UserDefaults.standard.string(forKey: defaultsKey), !fromDefaults.isEmpty {
                saveKeychainSyncId(fromDefaults)
                return fromDefaults
            }
            let newId = UUID().uuidString
            saveKeychainSyncId(newId)
            UserDefaults.standard.set(newId, forKey: defaultsKey)
            return newId
        }
        set {
            saveKeychainSyncId(newValue)
            UserDefaults.standard.set(newValue, forKey: defaultsKey)
        }
    }

    private func makeRequest(path: String, method: String = "GET", body: Data? = nil, contentType: String = "application/json") -> URLRequest? {
        guard let url = URL(string: "\(baseURL)\(path)") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue(appKey, forHTTPHeaderField: "X-App-Key")
        req.setValue(syncUserId, forHTTPHeaderField: "X-User-ID")
        if body != nil {
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
            req.httpBody = body
        }
        return req
    }

    /// Push local entries + media, then pull remote entries + missing media
    func syncAll(localEntries: [MoodEntry]) async -> [MoodEntry]? {
        // 1. Push all local entries (ensures existing v1 users' data is backed up to D1/R2)
        if !localEntries.isEmpty {
            _ = await pushEntries(localEntries)
        }

        // 2. Sync user profile (name + custom emojis)
        await syncProfile()

        // 3. Pull remote entries
        return await pullEntries()
    }

    func pullEntries() async -> [MoodEntry]? {
        guard let req = makeRequest(path: "/api/entries") else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(RemoteEntriesResponse.self, from: data)
            var result: [MoodEntry] = []

            for remote in decoded.entries {
                guard let id = UUID(uuidString: remote.id),
                      let mood = MoodType(rawValue: remote.mood) else { continue }
                let date = isoFormatter.date(from: remote.date)
                    ?? fallbackISOFormatter.date(from: remote.date)
                    ?? Date()
                let tags = remote.tags.compactMap { MoodTag(rawValue: $0) }

                // Download missing photo/audio from R2 if needed
                if let photoFile = remote.photoFileName, !MediaStorage.exists(fileName: photoFile) {
                    if let photoBytes = await downloadMedia(fileName: photoFile) {
                        MediaStorage.save(data: photoBytes, fileName: photoFile)
                    }
                }
                if let audioFile = remote.audioFileName, !MediaStorage.exists(fileName: audioFile) {
                    if let audioBytes = await downloadMedia(fileName: audioFile) {
                        MediaStorage.save(data: audioBytes, fileName: audioFile)
                    }
                }

                result.append(MoodEntry(
                    id: id,
                    date: date,
                    mood: mood,
                    customEmoji: remote.customEmoji,
                    spectrumMood: remote.spectrumMood,
                    customMoodName: remote.customMoodName,
                    customColorHex: remote.customColorHex,
                    customShape: remote.customShape,
                    note: remote.note,
                    tags: tags,
                    photoFileName: remote.photoFileName,
                    audioFileName: remote.audioFileName,
                    audioDuration: remote.audioDuration
                ))
            }
            return result
        } catch {
            print("⚠️ Cloud sync pull failed: \(error.localizedDescription)")
            return nil
        }
    }

    @discardableResult
    func pushEntries(_ entries: [MoodEntry]) async -> Bool {
        guard !entries.isEmpty else { return true }
        // Upload any local media files to R2 first
        for entry in entries {
            if let photoFile = entry.photoFileName, let bytes = entry.resolvedPhotoData {
                let mime = bytes.isGIF ? "image/gif" : "image/jpeg"
                await uploadMedia(fileName: photoFile, data: bytes, contentType: mime)
            }
            if let audioFile = entry.audioFileName, let bytes = entry.resolvedAudioData {
                await uploadMedia(fileName: audioFile, data: bytes, contentType: "audio/m4a")
            }
        }

        let payload = RemoteBatchRequest(entries: entries.map { entry in
            RemoteEntryDTO(
                id: entry.id.uuidString,
                date: isoFormatter.string(from: entry.date),
                mood: entry.mood.rawValue,
                customEmoji: entry.customEmoji,
                spectrumMood: entry.spectrumMood,
                customMoodName: entry.customMoodName,
                customColorHex: entry.customColorHex,
                customShape: entry.customShape,
                note: entry.note,
                tags: entry.tags.map(\.rawValue),
                photoFileName: entry.photoFileName,
                audioFileName: entry.audioFileName,
                audioDuration: entry.audioDuration
            )
        })

        guard let body = try? JSONEncoder().encode(payload),
              let req = makeRequest(path: "/api/entries/batch", method: "POST", body: body) else { return false }
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                print("☁️ Synced \(entries.count) entries to Cloudflare D1")
                return true
            }
            return false
        } catch {
            print("⚠️ Cloud push failed: \(error.localizedDescription)")
            return false
        }
    }

    @discardableResult
    func deleteRemoteEntry(id: UUID) async -> Bool {
        guard let req = makeRequest(path: "/api/entries/\(id.uuidString)", method: "DELETE") else { return false }
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse {
                return (200..<300).contains(http.statusCode) || http.statusCode == 404
            }
            return false
        } catch {
            return false
        }
    }

    func syncProfile() async {
        let name = UserDefaults.standard.string(forKey: "userName") ?? "User"
        let emojis = UserDefaults.standard.stringArray(forKey: "savedCustomEmojis") ?? []
        let payload = RemoteProfileDTO(name: name, savedCustomEmojis: emojis)
        guard let body = try? JSONEncoder().encode(payload),
              let req = makeRequest(path: "/api/profile", method: "PUT", body: body) else { return }
        _ = try? await URLSession.shared.data(for: req)
    }

    /// Fetch AI-generated Weekly Reflection story from Cloudflare Workers AI
    func fetchWeeklyStory() async -> WeeklyStoryResponse? {
        guard let req = makeRequest(path: "/api/insights/weekly-story", method: "GET") else { return nil }
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return try? JSONDecoder().decode(WeeklyStoryResponse.self, from: data)
    }

    private func uploadMedia(fileName: String, data: Data, contentType: String) async {
        let encoded = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName
        guard let req = makeRequest(path: "/api/media/\(encoded)", method: "PUT", body: data, contentType: contentType) else { return }
        _ = try? await URLSession.shared.data(for: req)
    }

    private func downloadMedia(fileName: String) async -> Data? {
        let encoded = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName
        guard let req = makeRequest(path: "/api/media/\(encoded)", method: "GET") else { return nil }
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return data
    }

    // MARK: - Keychain Helpers
    private func readKeychainSyncId() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func saveKeychainSyncId(_ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
        var addQuery = query
        addQuery[kSecValueData as String] = data
        SecItemAdd(addQuery as CFDictionary, nil)
    }
}

struct RemoteEntryDTO: Codable, Equatable {
    let id: String
    let date: String
    let mood: String
    let customEmoji: String?
    let spectrumMood: String?
    let customMoodName: String?
    let customColorHex: String?
    let customShape: String?
    let note: String
    let tags: [String]
    let photoFileName: String?
    let audioFileName: String?
    let audioDuration: TimeInterval?

    init(
        id: String,
        date: String,
        mood: String,
        customEmoji: String? = nil,
        spectrumMood: String? = nil,
        customMoodName: String? = nil,
        customColorHex: String? = nil,
        customShape: String? = nil,
        note: String,
        tags: [String],
        photoFileName: String? = nil,
        audioFileName: String? = nil,
        audioDuration: TimeInterval? = nil
    ) {
        self.id = id
        self.date = date
        self.mood = mood
        self.customEmoji = customEmoji
        self.spectrumMood = spectrumMood
        self.customMoodName = customMoodName
        self.customColorHex = customColorHex
        self.customShape = customShape
        self.note = note
        self.tags = tags
        self.photoFileName = photoFileName
        self.audioFileName = audioFileName
        self.audioDuration = audioDuration
    }
}

private struct RemoteBatchRequest: Codable {
    let entries: [RemoteEntryDTO]
}

private struct RemoteEntriesResponse: Codable {
    let entries: [RemoteEntryDTO]
}

private struct RemoteProfileDTO: Codable {
    let name: String
    let savedCustomEmojis: [String]
}

struct WeeklyStoryResponse: Codable {
    let headline: String
    let summary: String
    let topMood: String
    let entryCount: Int
}

// MARK: - App Group Helper
extension DataManager {
    /// Check if App Group is properly configured
    func verifyAppGroupConfiguration() -> Bool {
        guard let sharedDefaults = sharedDefaults else {
            print("❌ App Group verification failed: UserDefaults(suiteName:) returned nil")
            return false
        }

        // Try to write and read a test value
        let testKey = "appGroupTest"
        let testValue = "configured"

        sharedDefaults.set(testValue, forKey: testKey)
        sharedDefaults.synchronize()

        if let readValue = sharedDefaults.string(forKey: testKey), readValue == testValue {
            print("✅ App Group is properly configured")
            sharedDefaults.removeObject(forKey: testKey)
            return true
        } else {
            print("❌ App Group verification failed: Could not read written test value")
            return false
        }
    }
}
