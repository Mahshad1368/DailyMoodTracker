//
//  OnThisDayTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for On This Day (calendar-exact matching, leap/month-end skipping,
//  eligibility, priority, V1/V2 support, daily dismissal, hidden memories)
//

import Foundation
import XCTest
@testable import DailyMoodTracker

final class OnThisDayTests: XCTestCase {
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

        let suiteName = "test.onthisday.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer {
            testDefaults.removePersistentDomain(forName: suiteName)
        }

        let today = makeDate(2026, 6, 15, hour: 14, calendar: calendar)

        // 1. Exact 1-month-ago and 1-year-ago matching + priority (yearly > monthly > richness)
        let oneMonthNote = MoodEntry(
            date: makeDate(2026, 5, 15, hour: 10, calendar: calendar),
            mood: .happy,
            spectrumMood: SpectrumMoodCategory.happy.rawValue,
            note: "A quiet morning coffee in the sun",
            photoData: Data([0x01])
        )
        let oneYearNote = MoodEntry(
            date: makeDate(2025, 6, 15, hour: 18, calendar: calendar),
            mood: .sleepy, // V1 legacy
            spectrumMood: nil,
            note: "Evening walk"
        )
        let watchAutoNote = MoodEntry(
            date: makeDate(2025, 6, 15, hour: 9, calendar: calendar),
            mood: .neutral,
            note: "Logged from Apple Watch"
        )
        let emptyNote = MoodEntry(
            date: makeDate(2025, 6, 15, hour: 11, calendar: calendar),
            mood: .neutral,
            spectrumMood: SpectrumMoodCategory.calm.rawValue,
            note: "   "
        )

        let matches = OnThisDayEngine.memories(
            from: [oneMonthNote, oneYearNote, watchAutoNote, emptyNote],
            referenceDate: today,
            calendar: calendar,
            defaults: testDefaults
        )
        check(matches.count == 2, "Only eligible entries (excluding Watch auto-notes & empty notes) match")
        check(matches.first?.entry.id == oneYearNote.id, "Yearly anniversary outranks monthly anniversary even with photo")
        check(matches.first?.anniversary == .years(1), "1-year anniversary kind is .years(1)")
        check(matches.last?.anniversary == .oneMonth, "1-month anniversary kind is .oneMonth")

        // 2. Month-end skipping (Mar 31 -> Feb 28/29 must be skipped, not shifted)
        let mar31 = makeDate(2026, 3, 31, hour: 12, calendar: calendar)
        let feb28 = MoodEntry(
            date: makeDate(2026, 2, 28, hour: 12, calendar: calendar),
            mood: .neutral,
            spectrumMood: SpectrumMoodCategory.calm.rawValue,
            note: "End of February reflection"
        )
        let mar31Matches = OnThisDayEngine.memories(from: [feb28], referenceDate: mar31, calendar: calendar, defaults: testDefaults)
        check(mar31Matches.isEmpty, "Mar 31 skips Feb 28 rather than shifting month-end")

        // 3. Leap-day skipping (Feb 28, 2025 must NOT match Feb 29, 2024; Feb 29, 2024 -> 2025 skipped)
        let feb28_2025 = makeDate(2025, 2, 28, hour: 12, calendar: calendar)
        let feb29_2024 = MoodEntry(
            date: makeDate(2024, 2, 29, hour: 12, calendar: calendar),
            mood: .happy,
            note: "Leap day memory"
        )
        let leapMatches = OnThisDayEngine.memories(from: [feb29_2024], referenceDate: feb28_2025, calendar: calendar, defaults: testDefaults)
        check(leapMatches.isEmpty, "Non-leap year Feb 28 does not match Feb 29")

        // 4. Daily dismissal & Hidden memories
        check(!OnThisDayEngine.isDismissedToday(referenceDate: today, calendar: calendar, defaults: testDefaults), "Not dismissed initially")
        OnThisDayEngine.dismissForToday(referenceDate: today, calendar: calendar, defaults: testDefaults)
        check(OnThisDayEngine.isDismissedToday(referenceDate: today, calendar: calendar, defaults: testDefaults), "Dismissed for today")
        let nextDay = makeDate(2026, 6, 16, hour: 9, calendar: calendar)
        check(!OnThisDayEngine.isDismissedToday(referenceDate: nextDay, calendar: calendar, defaults: testDefaults), "Dismissal resets on next day")

        OnThisDayEngine.hideMemory(id: oneYearNote.id, defaults: testDefaults)
        let afterHide = OnThisDayEngine.memories(
            from: [oneMonthNote, oneYearNote],
            referenceDate: today,
            calendar: calendar,
            defaults: testDefaults
        )
        check(afterHide.count == 1 && afterHide.first?.entry.id == oneMonthNote.id, "Hidden memory is excluded without deleting original entry")

        OnThisDayEngine.unhideMemory(id: oneYearNote.id, defaults: testDefaults)
        let afterRestore = OnThisDayEngine.memories(
            from: [oneMonthNote, oneYearNote],
            referenceDate: today,
            calendar: calendar,
            defaults: testDefaults
        )
        check(afterRestore.count == 2, "Restoring hidden memory surfaces it again")

        print("SUMMARY: \(passed) passed, \(failed) failed")
        XCTAssertEqual(failed, 0)
    }
}
