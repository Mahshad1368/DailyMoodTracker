//
//  FutureLetterTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for FutureLetterStore: humane non-resetting day-count progress,
//  creation-date scoping, envelope unlock mood snapshots, archive flow,
//  and legacy timeCapsuleNote migration.
//

import Foundation
import XCTest
@testable import DailyMoodTracker

final class FutureLetterTests: XCTestCase {

    private func makeTempStore(suiteName: String) -> (FutureLetterStore, URL, UserDefaults) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("future_letters_\(UUID().uuidString).json")
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = FutureLetterStore(storageURL: url, defaults: defaults)
        return (store, url, defaults)
    }

    func testNonResettingProgressAcrossMissedDays() {
        let suite = "FutureLetterTests.progress.\(UUID().uuidString)"
        let (store, url, defaults) = makeTempStore(suiteName: suite)
        defer {
            try? FileManager.default.removeItem(at: url)
            defaults.removePersistentDomain(forName: suite)
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = cal.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 10))!

        store.sealNewLetter(body: "Keep going gently.", milestone: .twentyOne, now: start)
        let letter = store.activeLetter!

        // Entry BEFORE letter creation must not count
        var entries: [MoodEntry] = [
            MoodEntry(date: cal.date(byAdding: .day, value: -1, to: start)!, mood: .sad)
        ]

        // 20 days logged with a 5-day gap in the middle -> still 20 of 21, 1 more day!
        for offset in 0..<10 {
            let d = cal.date(byAdding: .day, value: offset, to: start)!
            entries.append(MoodEntry(date: d, mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue))
        }
        for offset in 15..<25 {
            let d = cal.date(byAdding: .day, value: offset, to: start)!
            entries.append(MoodEntry(date: d, mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue))
        }

        XCTAssertEqual(store.completedDays(for: letter, entries: entries, calendar: cal), 20)
        XCTAssertEqual(store.remainingDays(for: letter, entries: entries, calendar: cal), 1)
        XCTAssertFalse(store.isReadyToOpen(letter, entries: entries, calendar: cal))

        // Add 21st distinct day -> ready to open!
        let day21 = cal.date(byAdding: .day, value: 25, to: start)!
        entries.append(MoodEntry(date: day21, mood: .happy, spectrumMood: SpectrumMoodCategory.amazing.rawValue))
        XCTAssertTrue(store.isReadyToOpen(letter, entries: entries, calendar: cal))
    }

    func testUnlockingRecordsMoodSnapshotsAndArchivingFlow() {
        let suite = "FutureLetterTests.archive.\(UUID().uuidString)"
        let (store, url, defaults) = makeTempStore(suiteName: suite)
        defer {
            try? FileManager.default.removeItem(at: url)
            defaults.removePersistentDomain(forName: suite)
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))!

        store.sealNewLetter(body: "First letter", milestone: .seven, now: start)
        let entries: [MoodEntry] = (0..<7).map { offset in
            let d = cal.date(byAdding: .day, value: offset, to: start)!
            let cat: SpectrumMoodCategory = offset < 5 ? .happy : .calm
            return MoodEntry(date: d, mood: .happy, spectrumMood: cat.rawValue)
        }

        let openDate = cal.date(byAdding: .day, value: 7, to: start)!
        store.openActiveLetter(entries: entries, calendar: cal, now: openDate)

        XCTAssertNotNil(store.activeLetter?.openedAt)
        XCTAssertEqual(store.activeLetter?.moodSnapshots.first?.category, .happy)

        store.sealNewLetter(body: "Second letter", milestone: .thirty, now: openDate)
        XCTAssertEqual(store.archivedLetters.count, 1)
        XCTAssertEqual(store.archivedLetters.first?.body, "First letter")
        XCTAssertEqual(store.activeLetter?.body, "Second letter")
        XCTAssertEqual(store.activeLetter?.targetDays, 30)
    }

    func testLegacyTimeCapsuleMigration() {
        let suite = "FutureLetterTests.legacy.\(UUID().uuidString)"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("future_letters_legacy_\(UUID().uuidString).json")
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defaults.set("My Day 1 note", forKey: "timeCapsuleNote")
        defer {
            try? FileManager.default.removeItem(at: url)
            defaults.removePersistentDomain(forName: suite)
        }

        let store = FutureLetterStore(storageURL: url, defaults: defaults)
        XCTAssertEqual(store.activeLetter?.body, "My Day 1 note")
        XCTAssertEqual(store.activeLetter?.targetDays, 21)
        XCTAssertNil(defaults.string(forKey: "timeCapsuleNote"))
    }

    func testLegacyMigrationPreservesLegacyDataWhenSaveFails() {
        let suite = "FutureLetterTests.legacyFail.\(UUID().uuidString)"
        let unwritableURL = URL(fileURLWithPath: "/nonexistent_dir_\(UUID().uuidString)/letters.json")
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defaults.set("Keep me safe", forKey: "timeCapsuleNote")
        defaults.set(12345.0, forKey: "timeCapsuleUnlockTimestamp")
        defer {
            defaults.removePersistentDomain(forName: suite)
        }

        let store = FutureLetterStore(storageURL: unwritableURL, defaults: defaults)
        XCTAssertNil(store.activeLetter)
        XCTAssertEqual(defaults.string(forKey: "timeCapsuleNote"), "Keep me safe")
        XCTAssertEqual(defaults.double(forKey: "timeCapsuleUnlockTimestamp"), 12345.0)
        XCTAssertFalse(defaults.bool(forKey: "futureLetterLegacyMigrated"))
    }

    func testDeleteAllLettersClearsActiveArchiveFileAndLegacyKeys() {
        let suite = "FutureLetterTests.deleteAll.\(UUID().uuidString)"
        let (store, url, defaults) = makeTempStore(suiteName: suite)
        defer {
            try? FileManager.default.removeItem(at: url)
            defaults.removePersistentDomain(forName: suite)
        }

        let start = Date()
        store.sealNewLetter(body: "Archived letter", milestone: .seven, now: start)
        store.openActiveLetter(entries: [], now: start)
        store.sealNewLetter(body: "Active letter", milestone: .twentyOne, now: start)
        defaults.set("Leftover legacy", forKey: "timeCapsuleNote")
        defaults.set(999.0, forKey: "timeCapsuleUnlockTimestamp")

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertNotNil(store.activeLetter)
        XCTAssertEqual(store.archivedLetters.count, 1)

        store.deleteAllLetters()

        XCTAssertNil(store.activeLetter)
        XCTAssertTrue(store.archivedLetters.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertNil(defaults.string(forKey: "timeCapsuleNote"))
        XCTAssertNil(defaults.object(forKey: "timeCapsuleUnlockTimestamp"))
    }
}
