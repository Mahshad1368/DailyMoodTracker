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
    @Published var syncStatusText: String = "Connecting..."
    @Published var isSyncing: Bool = false

    // Use shared UserDefaults for App Group
    private let sharedDefaults: UserDefaults?

    init() {
        // Initialize with App Group UserDefaults
        self.sharedDefaults = UserDefaults(suiteName: appGroupID)

        if sharedDefaults == nil {
            print("⚠️ WARNING: Could not initialize App Group UserDefaults!")
            print("⚠️ Make sure '\(appGroupID)' is enabled in App Groups capability")
        }

        loadEntries()
        print("📊 DataManager initialized with \(entries.count) entries")

        // Sync existing local data to Cloudflare D1/R2 & pull any cloud entries
        syncWithCloud()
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

            entries = loaded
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

        guard let oldData = UserDefaults.standard.data(forKey: entriesKey) else {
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

        Task {
            await CloudSyncService.shared.pushEntries([newEntry])
        }

        print("➕ Added new entry: \(mood.name)")
        if let photoData = photoData {
            print("📷 Entry includes photo (\(photoData.count) bytes)")
        }
        if let audioData = audioData {
            print("🎤 Entry includes audio (\(audioData.count) bytes, \(audioDuration ?? 0)s)")
        }
    }

    /// Update an existing mood entry's mood, note, and tags while preserving attachments and timestamp
    func updateEntry(_ entry: MoodEntry, mood: MoodType, customEmoji: String? = nil, note: String, tags: [MoodTag]) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index] = MoodEntry(
            id: entry.id,
            date: entry.date,
            mood: mood,
            customEmoji: customEmoji ?? entry.customEmoji,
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
        print("✏️ Updated entry: \(mood.name)")

        Task {
            await CloudSyncService.shared.pushEntries([updated])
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

        print("🗑️ Deleted entry: \(entry.mood.name)")

        Task {
            await CloudSyncService.shared.deleteRemoteEntry(id: entry.id)
        }
    }

    /// Two-way local-first sync with Cloudflare D1 + R2 (preserves all existing user data)
    func syncWithCloud() {
        Task { @MainActor in
            isSyncing = true
            syncStatusText = "Syncing..."
            let localSnapshot = self.entries

            let merged = await CloudSyncService.shared.syncAll(localEntries: localSnapshot)
            if let merged {
                // Merge without dropping any local entries created during sync
                let currentIds = Set(self.entries.map(\.id))
                let mergedMap = Dictionary(uniqueKeysWithValues: merged.map { ($0.id, $0) })
                var combined = self.entries
                for item in merged where !currentIds.contains(item.id) {
                    combined.append(item)
                }
                // Update existing entries if needed and sort newest first
                combined = combined.map { mergedMap[$0.id] ?? $0 }.sorted { $0.date > $1.date }
                self.entries = combined
                self.saveEntries()
                self.syncStatusText = "Synced • \(self.entries.count) entries"
            } else {
                self.syncStatusText = "Saved locally (offline)"
            }
            isSyncing = false
        }
    }

    /// Current consecutive-day logging streak
    var currentStreak: Int {
        let calendar = Calendar.current
        var streak = 0
        var checkDate = calendar.startOfDay(for: Date())
        while entries.contains(where: { calendar.isDate($0.date, inSameDayAs: checkDate) }) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
            checkDate = prev
        }
        return streak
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
        Task {
            await CloudSyncService.shared.pushEntries(newEntries)
        }
    }
    #endif

    /// Generate a CSV export file in the temporary directory
    func exportCSVURL() -> URL? {
        var csv = "Date,Time,Mood,Score,Tags,Note\n"
        let isoDate = DateFormatter()
        isoDate.dateFormat = "yyyy-MM-dd"
        let isoTime = DateFormatter()
        isoTime.dateFormat = "HH:mm"

        for entry in entries.sorted(by: { $0.date > $1.date }) {
            let dateStr = isoDate.string(from: entry.date)
            let timeStr = isoTime.string(from: entry.date)
            let tagsStr = entry.tags.map(\.name).joined(separator: "; ")
            let escapedNote = entry.note
                .replacingOccurrences(of: "\"", with: "\"\"")
                .replacingOccurrences(of: "\n", with: " ")
            csv += "\(dateStr),\(timeStr),\(entry.mood.name),\(entry.mood.positivityScore),\"\(tagsStr)\",\"\(escapedNote)\"\n"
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
}

// MARK: - Cloudflare Backend Sync Service (Workers + D1 + R2)
final class CloudSyncService {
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
            await pushEntries(localEntries)
        }

        // 2. Sync user profile (name + custom emojis)
        await syncProfile()

        // 3. Pull remote entries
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

    func pushEntries(_ entries: [MoodEntry]) async {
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
                note: entry.note,
                tags: entry.tags.map(\.rawValue),
                photoFileName: entry.photoFileName,
                audioFileName: entry.audioFileName,
                audioDuration: entry.audioDuration
            )
        })

        guard let body = try? JSONEncoder().encode(payload),
              let req = makeRequest(path: "/api/entries/batch", method: "POST", body: body) else { return }
        do {
            let (_, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                print("☁️ Synced \(entries.count) entries to Cloudflare D1")
            }
        } catch {
            print("⚠️ Cloud push failed: \(error.localizedDescription)")
        }
    }

    func deleteRemoteEntry(id: UUID) async {
        guard let req = makeRequest(path: "/api/entries/\(id.uuidString)", method: "DELETE") else { return }
        _ = try? await URLSession.shared.data(for: req)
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

private struct RemoteEntryDTO: Codable {
    let id: String
    let date: String
    let mood: String
    let customEmoji: String?
    let note: String
    let tags: [String]
    let photoFileName: String?
    let audioFileName: String?
    let audioDuration: TimeInterval?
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
