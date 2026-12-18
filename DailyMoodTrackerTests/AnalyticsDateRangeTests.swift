//
//  AnalyticsDateRangeTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 02 (Unified Analytics Date Range) & ClayEmojiAssetResolver
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class AnalyticsDateRangeTests: XCTestCase {
    static var passed = 0
    static var failed = 0

    static func check(_ condition: Bool, _ name: String) {
        XCTAssertTrue(condition, name)
        if condition {
            passed += 1
            print("✅ PASS: \(name)")
        } else {
            failed += 1
            print("❌ FAIL: \(name)")
        }
    }

    static var berlinCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return cal
    }

    static func makeBerlinDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, _ second: Int = 0) -> Date {
        var comps = DateComponents()
        comps.timeZone = TimeZone(identifier: "Europe/Berlin")!
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = second
        return berlinCalendar.date(from: comps)!
    }

    func testAll() {
        Self.passed = 0
        Self.failed = 0
        Self.testMidnightBoundaries()
        Self.testMonthAndYearTransitions()
        Self.testLeapYears()
        Self.testDaylightSavingTransitionsBerlin()
        Self.testEmptyDataset()
        Self.testMultipleEntriesSameDayAndFutureExclusion()
        Self.testPreviousPeriodComparisons()
        Self.testClayEmojiAssetResolverCoverage()

        print("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print("Analytics & Clay Test Summary: \(Self.passed) passed, \(Self.failed) failed")
        XCTAssertEqual(Self.failed, 0)
    }

    // 1. Midnight boundaries
    static func testMidnightBoundaries() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 17, 0, 0)
        let bounds = AnalyticsDateRange.sevenDays.bounds(referenceDate: now, calendar: cal)

        // 7D = Dec 11 00:00:00 through Dec 17 17:00:00
        let expectedStart = makeBerlinDate(2026, 12, 11, 0, 0, 0)
        let justBeforeStart = makeBerlinDate(2026, 12, 10, 23, 59, 59)
        let exactStart = makeBerlinDate(2026, 12, 11, 0, 0, 0)

        check(bounds.start == expectedStart, "7D starts at exact midnight 6 days before today")
        check(!bounds.containsCurrent(justBeforeStart), "23:59:59 before start is excluded from current period")
        check(bounds.containsCurrent(exactStart), "00:00:00 on start day is included in current period")
        check(bounds.containsPrevious(justBeforeStart), "23:59:59 before start falls into previous period")
    }

    // 2. Month and year transitions
    static func testMonthAndYearTransitions() {
        let cal = berlinCalendar
        let jan5 = makeBerlinDate(2026, 1, 5, 14, 30, 0)

        let bounds7D = AnalyticsDateRange.sevenDays.bounds(referenceDate: jan5, calendar: cal)
        check(bounds7D.start == makeBerlinDate(2025, 12, 30, 0, 0, 0), "7D crosses year boundary cleanly to Dec 30, 2025")

        let bounds30D = AnalyticsDateRange.thirtyDays.bounds(referenceDate: jan5, calendar: cal)
        check(bounds30D.start == makeBerlinDate(2025, 12, 7, 0, 0, 0), "30D crosses year boundary cleanly to Dec 7, 2025")

        let march31 = makeBerlinDate(2026, 3, 31, 10, 0, 0)
        let bounds3M = AnalyticsDateRange.threeMonths.bounds(referenceDate: march31, calendar: cal)
        check(bounds3M.start == makeBerlinDate(2025, 12, 31, 0, 0, 0), "3M from Mar 31 crosses year boundary to Dec 31")
    }

    // 3. Leap years
    static func testLeapYears() {
        let cal = berlinCalendar
        let leapDay = makeBerlinDate(2024, 2, 29, 15, 0, 0)
        let bounds1Y = AnalyticsDateRange.oneYear.bounds(referenceDate: leapDay, calendar: cal)
        check(bounds1Y.start == makeBerlinDate(2023, 2, 28, 0, 0, 0), "1Y from Feb 29, 2024 clamps cleanly to Feb 28, 2023")

        let afterLeap = makeBerlinDate(2025, 2, 28, 15, 0, 0)
        let boundsAfter = AnalyticsDateRange.oneYear.bounds(referenceDate: afterLeap, calendar: cal)
        check(boundsAfter.start == makeBerlinDate(2024, 2, 28, 0, 0, 0), "1Y from Feb 28, 2025 anchors at Feb 28, 2024")
    }

    // 4. Daylight saving transitions in Europe/Berlin
    static func testDaylightSavingTransitionsBerlin() {
        let cal = berlinCalendar
        // Europe/Berlin DST starts Sunday Mar 29, 2026 (23-hour day) and ends Sunday Oct 25, 2026 (25-hour day)
        let afterSpringDST = makeBerlinDate(2026, 3, 31, 12, 0, 0)
        let springBounds = AnalyticsDateRange.sevenDays.bounds(referenceDate: afterSpringDST, calendar: cal)
        check(springBounds.start == makeBerlinDate(2026, 3, 25, 0, 0, 0), "7D across spring DST starts at local midnight Mar 25")

        let afterFallDST = makeBerlinDate(2026, 10, 27, 12, 0, 0)
        let fallBounds = AnalyticsDateRange.sevenDays.bounds(referenceDate: afterFallDST, calendar: cal)
        check(fallBounds.start == makeBerlinDate(2026, 10, 21, 0, 0, 0), "7D across fall DST starts at local midnight Oct 21")
    }

    // 5. Empty dataset
    static func testEmptyDataset() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 17, 0, 0)
        let dataset = AnalyticsPeriodDataset.build(from: [], range: .thirtyDays, referenceDate: now, calendar: cal)

        check(dataset.entryCount == 0, "Empty dataset entryCount is 0")
        check(dataset.daysLogged == 0, "Empty dataset daysLogged is 0")
        check(dataset.mostFrequentMood() == nil, "Empty dataset mostFrequentMood is nil")
        check(dataset.moodConnections().isEmpty, "Empty dataset moodConnections is empty")
        check(dataset.patterns().isEmpty, "Empty dataset patterns is empty")
    }

    // 6. Multiple entries on the same day + future exclusion
    static func testMultipleEntriesSameDayAndFutureExclusion() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 16, 0, 0)
        let entries = [
            MoodEntry(date: makeBerlinDate(2026, 12, 17, 9, 0, 0), mood: .happy, tags: [.exercise]),
            MoodEntry(date: makeBerlinDate(2026, 12, 17, 14, 0, 0), mood: .happy, tags: [.work]),
            MoodEntry(date: makeBerlinDate(2026, 12, 16, 20, 0, 0), mood: .sad, tags: [.work]),
            // Future entry (should be excluded!)
            MoodEntry(date: makeBerlinDate(2026, 12, 18, 9, 0, 0), mood: .angry)
        ]

        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now, calendar: cal)
        check(dataset.entryCount == 3, "Future entry excluded; 3 entries in 7D")
        check(dataset.daysLogged == 2, "2 unique calendar days logged across 3 entries")
        check(dataset.count(for: .happy) == 2 && dataset.count(for: .sad) == 1, "Mood counts match shared dataset")
        check(dataset.mostFrequentMood() == .happy, "Most frequent mood is Happy")
    }

    // 7. Previous-period comparisons
    static func testPreviousPeriodComparisons() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 16, 0, 0)
        let entries = [
            // Current 7D: Dec 11 .. Dec 17 (2 entries)
            MoodEntry(date: makeBerlinDate(2026, 12, 17, 10, 0, 0), mood: .happy),
            MoodEntry(date: makeBerlinDate(2026, 12, 11, 0, 0, 0), mood: .neutral),
            // Previous 7D: Dec 4 .. Dec 10 (1 entry)
            MoodEntry(date: makeBerlinDate(2026, 12, 4, 12, 0, 0), mood: .sad),
            // Older than previous 7D: Dec 3 (excluded from both)
            MoodEntry(date: makeBerlinDate(2026, 12, 3, 23, 59, 59), mood: .angry)
        ]

        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now, calendar: cal)
        check(dataset.entryCount == 2, "Current 7D has 2 entries")
        check(dataset.previousEntryCount == 1, "Previous 7D has 1 entry")
        check(dataset.entryCountDelta == 1, "Delta vs previous period is +1")
    }

    // 8. ClayEmojiAssetResolver coverage
    static func testClayEmojiAssetResolverCoverage() {
        let eightMoods: [String] = ["🤩", "😊", "😌", "😐", "😔", "😰", "😡", "😴"]
        for emoji in eightMoods {
            check(ClayEmojiAssetResolver.assetName(for: emoji) != nil, "Clay asset exists for \(emoji)")
        }
        check(ClayEmojiAssetResolver.assetName(for: "⚽️") == nil, "Custom emoji ⚽️ has no clay asset and falls back to native")
    }
}
