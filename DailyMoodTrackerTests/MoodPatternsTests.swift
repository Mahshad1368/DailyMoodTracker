//
//  MoodPatternsTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 09: Your Patterns (proportion-based time-of-day, repeated weekdays,
//  period comparisons, emotional variety, non-duplicating tag patterns, zero-baseline safety)
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class MoodPatternsTests: XCTestCase {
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

    func makeDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0, calendar: Calendar) -> Date {
        var comp = DateComponents()
        comp.year = year
        comp.month = month
        comp.day = day
        comp.hour = hour
        comp.minute = minute
        return calendar.date(from: comp)!
    }

    func makeEntry(
        date: Date,
        mood: MoodType = .neutral,
        spectrum: SpectrumMoodCategory,
        tags: [MoodTag] = []
    ) -> MoodEntry {
        MoodEntry(
            date: date,
            mood: mood,
            spectrumMood: spectrum.rawValue,
            note: "",
            tags: tags
        )
    }

    func testAll() {
        passed = 0
        failed = 0
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "en_US_POSIX")

        // 1. Time-of-day explicit boundaries
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 5, minute: 59, calendar: calendar), calendar: calendar) == .night, "05:59 is Night")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 6, minute: 0, calendar: calendar), calendar: calendar) == .morning, "06:00 is Morning")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 12, minute: 0, calendar: calendar), calendar: calendar) == .afternoon, "12:00 is Afternoon")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 18, minute: 0, calendar: calendar), calendar: calendar) == .evening, "18:00 is Evening")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 22, minute: 0, calendar: calendar), calendar: calendar) == .night, "22:00 is Night")

        // 2. Empty & single-day low sample size (never forces a pattern)
        check(
            MoodPatternsEngine.analyze(currentEntries: [], previousEntries: [], range: .sevenDays, calendar: calendar).isEmpty,
            "Empty dataset produces no patterns"
        )
        let singleDayEntries = (0..<6).map { i in
            makeEntry(date: makeDate(2026, 12, 17, hour: 9 + i, calendar: calendar), mood: .happy, spectrum: .happy)
        }
        check(
            MoodPatternsEngine.analyze(currentEntries: singleDayEntries, previousEntries: [], range: .sevenDays, calendar: calendar).isEmpty,
            "Single-day entries do not force multi-day patterns"
        )

        // 3. Time-of-day proportion vs raw count (8/10 Morning Happy = 80% > 12/40 Afternoon Happy = 30%)
        var propEntries: [MoodEntry] = []
        for i in 0..<10 {
            propEntries.append(makeEntry(
                date: makeDate(2026, 12, 10 + (i % 5), hour: 9, calendar: calendar),
                mood: i < 8 ? .happy : .neutral,
                spectrum: i < 8 ? .happy : .neutral
            ))
        }
        for i in 0..<40 {
            propEntries.append(makeEntry(
                date: makeDate(2026, 12, 10 + (i % 5), hour: 14, calendar: calendar),
                mood: i < 12 ? .happy : .neutral,
                spectrum: i < 12 ? .happy : .neutral
            ))
        }
        let propPatterns = MoodPatternsEngine.analyze(
            currentEntries: propEntries,
            previousEntries: [],
            range: .thirtyDays,
            calendar: calendar
        )
        let timePattern = propPatterns.first(where: { $0.type == .timeOfDay })
        check(timePattern != nil, "Time-of-day pattern detected")
        check(timePattern?.message.contains("80%") == true && timePattern?.message.contains("morning") == true, "Morning (8/10 = 80%) beats Afternoon (12/40 = 30%) by proportion")

        // 4. Day of week requires repeated weekdays
        // 4 entries on a SINGLE Monday (2026-12-14) + 5 entries on other days -> should NOT report weekday pattern
        let singleMondayEntries = (0..<4).map { i in
            makeEntry(date: makeDate(2026, 12, 14, hour: 9 + i, calendar: calendar), spectrum: .calm)
        } + (0..<5).map { i in
            makeEntry(date: makeDate(2026, 12, 15 + (i % 2), hour: 10 + i, calendar: calendar), spectrum: .anxious)
        }
        let singleMonPatterns = MoodPatternsEngine.analyze(
            currentEntries: singleMondayEntries,
            previousEntries: [],
            range: .sevenDays,
            calendar: calendar
        )
        check(!singleMonPatterns.contains(where: { $0.type == .dayOfWeek }), "Single Monday does not trigger weekday pattern")

        // Repeated Mondays (2026-12-07 and 2026-12-14) -> triggers weekday pattern
        let repeatedMondayEntries = [
            makeEntry(date: makeDate(2026, 12, 7, hour: 9, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 7, hour: 14, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 14, hour: 9, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 14, hour: 14, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 8, hour: 10, calendar: calendar), spectrum: .anxious),
            makeEntry(date: makeDate(2026, 12, 9, hour: 10, calendar: calendar), spectrum: .anxious),
            makeEntry(date: makeDate(2026, 12, 10, hour: 10, calendar: calendar), spectrum: .anxious),
            makeEntry(date: makeDate(2026, 12, 11, hour: 10, calendar: calendar), spectrum: .anxious)
        ]
        let repMonPatterns = MoodPatternsEngine.analyze(
            currentEntries: repeatedMondayEntries,
            previousEntries: [],
            range: .thirtyDays,
            calendar: calendar
        )
        let weekdayPat = repMonPatterns.first(where: { $0.type == .dayOfWeek })
        check(weekdayPat != nil && weekdayPat?.message.contains("Monday") == true, "Repeated Mondays trigger Monday pattern")

        // 5. Period comparison & zero-baseline safety
        let currentPeriod = (0..<6).map { i in
            makeEntry(date: makeDate(2026, 12, 12 + (i % 4), hour: 11, calendar: calendar), spectrum: i < 5 ? .happy : .calm)
        }
        let zeroPrevPatterns = MoodPatternsEngine.analyze(
            currentEntries: currentPeriod,
            previousEntries: [],
            range: .sevenDays,
            calendar: calendar
        )
        check(!zeroPrevPatterns.contains(where: { $0.type == .periodChange }), "Zero previous baseline suppresses period comparison")

        let prevPeriod = (0..<6).map { i in
            makeEntry(date: makeDate(2026, 12, 5 + (i % 4), hour: 11, calendar: calendar), spectrum: i < 1 ? .happy : .tired)
        }
        let validPrevPatterns = MoodPatternsEngine.analyze(
            currentEntries: currentPeriod,
            previousEntries: prevPeriod,
            range: .sevenDays,
            calendar: calendar
        )
        check(validPrevPatterns.contains(where: { $0.type == .periodChange }), "Valid previous baseline surfaces period comparison")

        // 6. Emotional variety & non-duplicating activity associations & max 3 cap
        let varietyEntries: [MoodEntry] = [
            makeEntry(date: makeDate(2026, 12, 12, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 13, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 14, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 15, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 16, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 16, hour: 15, calendar: calendar), spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 17, hour: 15, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 17, hour: 19, calendar: calendar), spectrum: .sad),
            makeEntry(date: makeDate(2026, 12, 17, hour: 20, calendar: calendar), spectrum: .anxious)
        ]
        let noExclude = MoodPatternsEngine.analyze(
            currentEntries: varietyEntries,
            previousEntries: prevPeriod,
            range: .sevenDays,
            calendar: calendar,
            excludedTags: [],
            thresholds: MoodPatternThresholds(
                minimumTimeSlotEntries: 4, minimumTimeSlotDistinctDays: 2, minimumTimeSlotProportionDiff: 15,
                minimumWeekdayEntries: 4, minimumRepeatedWeekdays: 2, minimumOtherWeekdaysEntries: 4, minimumWeekdayProportionDiff: 15,
                minimumPeriodChangeEntries: 5, minimumPeriodChangeDistinctDays: 3, minimumPeriodChangePercentPointDiff: 12,
                minimumVarietyEntries: 5, minimumVarietyDistinctDays: 3,
                minimumActivityPatternEntries: 5, minimumActivityPatternDistinctDays: 3,
                maxObservations: 10
            )
        )
        check(noExclude.contains(where: { $0.type == .emotionalVariety && $0.message.contains("5 different emotions") }), "Emotional variety counts 5 distinct Spectrum emotions")
        check(noExclude.contains(where: { $0.type == .activityAssociation && $0.message.contains("Outdoors") }), "Outdoors tag pattern detected when not excluded")

        let withExclude = MoodPatternsEngine.analyze(
            currentEntries: varietyEntries,
            previousEntries: prevPeriod,
            range: .sevenDays,
            calendar: calendar,
            excludedTags: [.outdoors]
        )
        check(!withExclude.contains(where: { $0.type == .activityAssociation }), "Excluded Mood Connections tags are not duplicated in Your Patterns")
        check(withExclude.count <= 3, "Default maxObservations caps output at 3")

        print("SUMMARY: \(passed) passed, \(failed) failed")
        XCTAssertEqual(failed, 0)
    }
}
