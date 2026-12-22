//
//  WeeklyStoriesArchiveTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 11: Weekly Stories Archive (persistence, deduplication,
//  month/year grouping, year transitions, historical edits/deletions, privacy)
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class WeeklyStoriesArchiveTests: XCTestCase {
    var passed = 0
    var failed = 0

    func check(_ condition: Bool, _ name: String) {
        XCTAssertTrue(condition, name)
        if condition {
            passed += 1
            print("✅ PASS: \(name)")
        } else {
            failed += 1
            print("❌ FAIL: \(name)")
        }
    }

    func makeDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, calendar: Calendar) -> Date {
        var comp = DateComponents()
        comp.year = year
        comp.month = month
        comp.day = day
        comp.hour = hour
        return calendar.date(from: comp)!
    }

    func testAll() {
        passed = 0
        failed = 0
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "en_US_POSIX")

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_weekly_archive_\(UUID().uuidString).json")
        let suiteName = "test.weekly.archive.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer {
            try? FileManager.default.removeItem(at: tempURL)
            testDefaults.removePersistentDomain(forName: suiteName)
        }

        // 1. Empty archive
        let store = WeeklyStoryArchiveStore(storageURL: tempURL, defaults: testDefaults)
        check(store.stories.isEmpty, "New archive starts empty")
        check(store.groupedStories(calendar: calendar).isEmpty, "Empty archive has no month groups")

        // 2. First weekly report + duplicate generation attempt
        let dec17 = makeDate(2026, 12, 17, hour: 18, calendar: calendar)
        let sensitiveEntry = MoodEntry(
            date: dec17,
            mood: .happy,
            spectrumMood: SpectrumMoodCategory.happy.rawValue,
            note: "SECRET_PRIVATE_NOTE_DO_NOT_ARCHIVE",
            tags: [.exercise]
        )
        let t1 = makeDate(2026, 12, 17, hour: 19, calendar: calendar)
        let t2 = makeDate(2026, 12, 17, hour: 20, calendar: calendar)
        let decReport = WeeklyStoryEngine.build(allEntries: [sensitiveEntry], referenceDate: dec17, calendar: calendar)
        store.recordIfEligible(report: decReport, now: t1)
        store.recordIfEligible(report: decReport, now: t2) // Duplicate attempt for same week

        check(store.stories.count == 1, "Duplicate generation for same week does not create duplicate archive entries")
        check(store.stories[0].generatedAt == t1, "Duplicate recordIfEligible preserves original generatedAt")
        check(store.stories[0].calculationVersion == ArchivedWeeklyStory.currentCalculationVersion, "Calculation version persisted")
        check(store.stories[0].entryCount == 1, "First weekly report records 1 check-in")

        // Legacy JSON without shareHeadline decodes cleanly
        let legacyJSON = """
        [{"id":"2026-W50","intervalStart":"2026-12-04T00:00:00Z","intervalEnd":"2026-12-10T23:59:59Z","formattedInterval":"Dec 4 – Dec 10","entryCount":3,"distinctDaysCount":2,"distinctEmotionsCount":1,"dominantCategoryRaw":"calm","dominantEmoji":"😌","summarySubtitle":"3 check-ins","calculationVersion":1,"generatedAt":"2026-12-10T18:00:00Z"}]
        """
        let legacyDecoder = JSONDecoder()
        legacyDecoder.dateDecodingStrategy = .iso8601
        let decodedLegacy = try? legacyDecoder.decode([ArchivedWeeklyStory].self, from: Data(legacyJSON.utf8))
        check(decodedLegacy?.count == 1 && decodedLegacy?.first?.shareHeadline == nil, "Legacy archived JSON without shareHeadline decodes cleanly")

        // Verify sensitive note is NOT stored in archive JSON
        let rawJSON = (try? String(contentsOf: tempURL, encoding: .utf8)) ?? ""
        check(!rawJSON.contains("SECRET_PRIVATE_NOTE_DO_NOT_ARCHIVE"), "Sensitive note text is not duplicated in archive JSON")

        // 3. Multiple months & year transitions (Dec 2025, Jan 2026, Dec 2026)
        let dec2025 = makeDate(2025, 12, 20, hour: 15, calendar: calendar)
        let jan2026 = makeDate(2026, 1, 10, hour: 15, calendar: calendar)
        let eDec2025 = MoodEntry(date: dec2025, mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue)
        let eJan2026 = MoodEntry(date: jan2026, mood: .sad, spectrumMood: SpectrumMoodCategory.sad.rawValue)

        let reportDec2025 = WeeklyStoryEngine.build(allEntries: [eDec2025], referenceDate: dec2025, calendar: calendar)
        let reportJan2026 = WeeklyStoryEngine.build(allEntries: [eJan2026], referenceDate: jan2026, calendar: calendar)
        store.recordIfEligible(report: reportDec2025)
        store.recordIfEligible(report: reportJan2026)

        let groups = store.groupedStories(calendar: calendar)
        check(groups.count == 3, "Grouped into 3 distinct month-year sections across 2025 and 2026")
        check(groups[0].title == "December 2026" && groups[1].title == "January 2026" && groups[2].title == "December 2025", "Groups sorted most recent first across year transition")

        // 4. App relaunch / offline reload round-trip
        let reloadedStore = WeeklyStoryArchiveStore(storageURL: tempURL, defaults: testDefaults)
        check(reloadedStore.stories.count == 3, "All 3 archived stories survive app relaunch / offline reload")

        // 5. Historical entry edit -> regenerates summary while keeping original interval
        let originalIntervalStart = decReport.intervalStart
        let originalIntervalEnd = decReport.intervalEnd
        let editedEntry = MoodEntry(
            id: sensitiveEntry.id,
            date: dec17,
            mood: .neutral,
            spectrumMood: SpectrumMoodCategory.calm.rawValue,
            note: "Edited",
            tags: []
        )
        reloadedStore.reconcile(with: [editedEntry, eJan2026, eDec2025], calendar: calendar)
        let updatedDec = reloadedStore.stories.first(where: { $0.id == decReport.weekIdentifier })!
        check(updatedDec.dominantCategory == .calm, "Historical edit updates archived dominant mood to Calm")
        check(updatedDec.intervalStart == originalIntervalStart && updatedDec.intervalEnd == originalIntervalEnd, "Original reporting period is not altered on edit")

        // 6. Historical entry deletion -> removes archived report + personal reflection when week becomes empty
        testDefaults.set("Private reflection for Jan", forKey: "weeklyStoryReflection_\(reportJan2026.weekIdentifier)")
        check(reloadedStore.hasReflection(for: reportJan2026.weekIdentifier), "Reflection saved before deletion")

        reloadedStore.reconcile(with: [editedEntry, eDec2025], calendar: calendar) // eJan2026 deleted
        check(!reloadedStore.stories.contains(where: { $0.id == reportJan2026.weekIdentifier }), "Deleting all entries in a week removes its archived report")
        check(!reloadedStore.hasReflection(for: reportJan2026.weekIdentifier), "Deleting archived week removes its personal reflection so deleted data is not retained")

        // 7. Backfill completed weeks without duplicating existing weekIdentifiers or shifting intervals
        let nov2026 = makeDate(2026, 11, 10, hour: 12, calendar: calendar)
        let eNov2026 = MoodEntry(date: nov2026, mood: .happy, spectrumMood: SpectrumMoodCategory.amazing.rawValue)
        let countBeforeBackfill = reloadedStore.stories.count
        reloadedStore.backfillCompletedWeeks(
            from: [editedEntry, eDec2025, eNov2026],
            referenceDate: dec17,
            calendar: calendar
        )
        check(reloadedStore.stories.count == countBeforeBackfill + 1, "Backfill adds eligible past completed week")
        let novComps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: nov2026)
        let novWeekId = "\(novComps.yearForWeekOfYear ?? 2026)-W\(novComps.weekOfYear ?? 1)"
        check(reloadedStore.stories.contains(where: { $0.id == novWeekId }), "Backfilled story uses stable weekIdentifier")

        // Running backfill again does not duplicate
        reloadedStore.backfillCompletedWeeks(
            from: [editedEntry, eDec2025, eNov2026],
            referenceDate: dec17,
            calendar: calendar
        )
        check(reloadedStore.stories.filter({ $0.id == novWeekId }).count == 1, "Backfill never duplicates existing weekIdentifier")
        let postBackfillDec = reloadedStore.stories.first(where: { $0.id == decReport.weekIdentifier })!
        check(postBackfillDec.intervalStart == originalIntervalStart && postBackfillDec.intervalEnd == originalIntervalEnd, "Backfill does not alter existing intervals")

        print("SUMMARY: \(passed) passed, \(failed) failed")
        XCTAssertEqual(failed, 0)
    }
}
