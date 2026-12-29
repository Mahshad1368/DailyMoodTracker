//
//  FutureLetterStore.swift
//  DailyMoodTracker
//
//  Manages "Letters to My Future Self" with humane non-resetting day-count
//  milestones (7, 21, 30, 90 days), dominant mood snapshots on unlock,
//  and an archive of past letters.
//

import Combine
import Foundation

enum FutureLetterMilestone: Int, Codable, CaseIterable, Identifiable {
    case seven = 7
    case twentyOne = 21
    case thirty = 30
    case ninety = 90

    var id: Int { rawValue }

    var emoji: String {
        switch self {
        case .seven: return "🌱"
        case .twentyOne: return "🌿"
        case .thirty: return "🌳"
        case .ninety: return "🌸"
        }
    }

    var title: String {
        L10n.format("After %lld days", rawValue)
    }

    var shortLabel: String {
        L10n.format("%lld days", rawValue)
    }
}

struct FutureLetterMoodSnapshot: Codable, Equatable {
    let categoryRaw: String
    let percentage: Int

    var category: SpectrumMoodCategory {
        SpectrumMoodCategory(rawValue: categoryRaw) ?? .neutral
    }
}

struct FutureLetter: Identifiable, Codable, Equatable {
    let id: UUID
    let body: String
    let createdAt: Date
    let targetDays: Int
    var openedAt: Date?
    var moodSnapshots: [FutureLetterMoodSnapshot]

    init(
        id: UUID = UUID(),
        body: String,
        createdAt: Date = Date(),
        targetDays: Int,
        openedAt: Date? = nil,
        moodSnapshots: [FutureLetterMoodSnapshot] = []
    ) {
        self.id = id
        self.body = body
        self.createdAt = createdAt
        self.targetDays = targetDays
        self.openedAt = openedAt
        self.moodSnapshots = moodSnapshots
    }
}

private struct FutureLetterStoragePayload: Codable {
    var activeLetter: FutureLetter?
    var archivedLetters: [FutureLetter]
}

final class FutureLetterStore: ObservableObject {
    static let shared = FutureLetterStore()

    @Published private(set) var activeLetter: FutureLetter?
    @Published private(set) var archivedLetters: [FutureLetter] = []

    private let storageURL: URL
    private let defaults: UserDefaults
    private static let legacyMigratedKey = "futureLetterLegacyMigrated"

    init(storageURL: URL? = nil, defaults: UserDefaults = .standard) {
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.storageURL = docs.appendingPathComponent("future_letters.json")
        }
        self.defaults = defaults
        load()
        migrateLegacyCapsuleIfNeeded()
    }

    // MARK: - Humane Day-Count Progress (Never Resets on Missed Days)

    func entriesInWindow(for letter: FutureLetter, entries: [MoodEntry], calendar: Calendar = .current) -> [MoodEntry] {
        let startDay = calendar.startOfDay(for: letter.createdAt)
        let endExclusive: Date? = letter.openedAt.flatMap { opened in
            let openDay = calendar.startOfDay(for: opened)
            return calendar.date(byAdding: .day, value: 1, to: openDay)
        }
        return entries.filter { entry in
            guard entry.date >= startDay else { return false }
            if let endExclusive, entry.date >= endExclusive { return false }
            return true
        }
    }

    func completedDays(for letter: FutureLetter, entries: [MoodEntry], calendar: Calendar = .current) -> Int {
        let scoped = entriesInWindow(for: letter, entries: entries, calendar: calendar)
        return Set(scoped.map { calendar.startOfDay(for: $0.date) }).count
    }

    func remainingDays(for letter: FutureLetter, entries: [MoodEntry], calendar: Calendar = .current) -> Int {
        let done = completedDays(for: letter, entries: entries, calendar: calendar)
        return max(0, letter.targetDays - done)
    }

    func isReadyToOpen(_ letter: FutureLetter, entries: [MoodEntry], calendar: Calendar = .current) -> Bool {
        completedDays(for: letter, entries: entries, calendar: calendar) >= letter.targetDays
    }

    func dominantMoodSnapshots(for letter: FutureLetter, entries: [MoodEntry], calendar: Calendar = .current) -> [FutureLetterMoodSnapshot] {
        let scoped = entriesInWindow(for: letter, entries: entries, calendar: calendar)
        guard !scoped.isEmpty else { return [] }
        let days = Set(scoped.map { calendar.startOfDay(for: $0.date) }).count
        let overview = MoodOverviewSummary.build(from: scoped, daysLogged: days)
        return overview.categories.prefix(3).map {
            FutureLetterMoodSnapshot(categoryRaw: $0.category.rawValue, percentage: $0.percentage)
        }
    }

    // MARK: - Mutations

    func sealNewLetter(body: String, milestone: FutureLetterMilestone, now: Date = Date()) {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let existing = activeLetter, existing.openedAt != nil {
            archivedLetters.insert(existing, at: 0)
        }

        activeLetter = FutureLetter(
            body: trimmed,
            createdAt: now,
            targetDays: milestone.rawValue
        )
        save()
    }

    func openActiveLetter(entries: [MoodEntry], calendar: Calendar = .current, now: Date = Date()) {
        guard var letter = activeLetter else { return }
        guard letter.openedAt == nil else { return }
        letter.openedAt = now
        letter.moodSnapshots = dominantMoodSnapshots(for: letter, entries: entries, calendar: calendar)
        activeLetter = letter
        save()
    }

    func archiveOpenedActiveLetter() {
        guard let existing = activeLetter, existing.openedAt != nil else { return }
        archivedLetters.insert(existing, at: 0)
        activeLetter = nil
        save()
    }

    func deleteAllLetters() {
        activeLetter = nil
        archivedLetters = []
        try? FileManager.default.removeItem(at: storageURL)
        defaults.removeObject(forKey: "timeCapsuleNote")
        defaults.removeObject(forKey: "timeCapsuleUnlockTimestamp")
        defaults.set(true, forKey: Self.legacyMigratedKey)
    }

    // MARK: - Persistence & Migration

    private func load() {
        guard let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(FutureLetterStoragePayload.self, from: data) else {
            return
        }
        activeLetter = payload.activeLetter
        archivedLetters = payload.archivedLetters
    }

    @discardableResult
    private func save() -> Bool {
        let payload = FutureLetterStoragePayload(activeLetter: activeLetter, archivedLetters: archivedLetters)
        guard let data = try? JSONEncoder().encode(payload) else { return false }
        do {
            try data.write(to: storageURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func exportPayloadData() -> Data? {
        let payload = FutureLetterStoragePayload(activeLetter: activeLetter, archivedLetters: archivedLetters)
        return try? JSONEncoder().encode(payload)
    }

    @MainActor
    func mergeFromCloud(payloadData: Data) {
        guard let remote = try? JSONDecoder().decode(FutureLetterStoragePayload.self, from: payloadData) else {
            return
        }

        // Merge archived letters by ID (preferring opened copy if duplicated)
        var archivedById: [UUID: FutureLetter] = [:]
        for letter in archivedLetters {
            archivedById[letter.id] = letter
        }
        for letter in remote.archivedLetters {
            if let existing = archivedById[letter.id] {
                if existing.openedAt == nil && letter.openedAt != nil {
                    archivedById[letter.id] = letter
                }
            } else {
                archivedById[letter.id] = letter
            }
        }

        // Merge active letter
        var mergedActive = activeLetter
        if let localActive = activeLetter, let remoteActive = remote.activeLetter {
            if localActive.id == remoteActive.id {
                if localActive.openedAt == nil && remoteActive.openedAt != nil {
                    mergedActive = remoteActive
                }
            } else if remoteActive.createdAt > localActive.createdAt {
                mergedActive = remoteActive
                if localActive.openedAt != nil {
                    archivedById[localActive.id] = localActive
                }
            } else if remoteActive.openedAt != nil {
                archivedById[remoteActive.id] = remoteActive
            }
        } else if mergedActive == nil {
            mergedActive = remote.activeLetter
        }

        // Avoid keeping the active letter duplicated in archivedLetters
        if let activeId = mergedActive?.id {
            archivedById.removeValue(forKey: activeId)
        }

        let mergedArchived = archivedById.values.sorted { $0.createdAt > $1.createdAt }
        if mergedActive != activeLetter || mergedArchived != archivedLetters {
            activeLetter = mergedActive
            archivedLetters = mergedArchived
            save()
        }
    }

    private func migrateLegacyCapsuleIfNeeded() {
        guard !defaults.bool(forKey: Self.legacyMigratedKey) else { return }

        guard activeLetter == nil,
              let legacyNote = defaults.string(forKey: "timeCapsuleNote")?.trimmingCharacters(in: .whitespacesAndNewlines),
              !legacyNote.isEmpty else {
            defaults.set(true, forKey: Self.legacyMigratedKey)
            return
        }

        let migratedLetter = FutureLetter(
            body: legacyNote,
            createdAt: Date(),
            targetDays: FutureLetterMilestone.twentyOne.rawValue
        )
        activeLetter = migratedLetter
        guard save() else {
            activeLetter = nil
            return
        }

        defaults.set(true, forKey: Self.legacyMigratedKey)
        defaults.removeObject(forKey: "timeCapsuleNote")
        defaults.removeObject(forKey: "timeCapsuleUnlockTimestamp")
    }
}
