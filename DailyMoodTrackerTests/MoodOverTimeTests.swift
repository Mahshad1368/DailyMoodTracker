//
//  MoodOverTimeTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 07: Mood Over Time (100% stacked buckets, no scoring/interpolation)
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class MoodOverTimeTests: XCTestCase {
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

    static func makeBerlinDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        var comps = DateComponents()
        comps.timeZone = TimeZone(identifier: "Europe/Berlin")!
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        return berlinCalendar.date(from: comps)!
    }

    func testAll() {
        Self.passed = 0
        Self.failed = 0
        Self.testSevenDayDailyBucketsAndEmptyDays()
        Self.testThirtyDayDailyBuckets()
        Self.testThreeMonthWeeklyBuckets()
        Self.testOneYearMonthlyBuckets()
        Self.testStackedPercentagesAndStableOrder()

        print("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print("Mood Over Time Test Summary: \(Self.passed) passed, \(Self.failed) failed")
        XCTAssertEqual(Self.failed, 0)
    }

    static func testSevenDayDailyBucketsAndEmptyDays() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 17)
        let entries = [
            MoodEntry(date: makeBerlinDate(2026, 12, 17, 10), mood: .happy, spectrumMood: "happy"),
            MoodEntry(date: makeBerlinDate(2026, 12, 17, 14), mood: .sad, spectrumMood: "sad"),
            MoodEntry(date: makeBerlinDate(2026, 12, 15, 11), mood: .angry, spectrumMood: "angry")
        ]
        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now, calendar: cal)
        let buckets = dataset.moodOverTimeBuckets()

        check(buckets.count == 7, "7D produces exactly 7 daily buckets")
        let emptyBuckets = buckets.filter(\.isEmpty)
        check(emptyBuckets.count == 5, "5 empty days remain empty positions")
        check(emptyBuckets.allSatisfy { $0.segments.isEmpty }, "Empty days are not filled with Neutral or interpolated")
        let todayBucket = buckets.last!
        check(todayBucket.totalCount == 2, "Today bucket has 2 check-ins")
        check(todayBucket.segments.map(\.percentage).reduce(0, +) == 100, "Today bucket segments sum to 100%")
    }

    static func testThirtyDayDailyBuckets() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 17)
        let dataset = AnalyticsPeriodDataset.build(from: [], range: .thirtyDays, referenceDate: now, calendar: cal)
        let buckets = dataset.moodOverTimeBuckets()
        check(buckets.count == 30, "30D produces exactly 30 daily buckets")
    }

    static func testThreeMonthWeeklyBuckets() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 17)
        let entries = [
            MoodEntry(date: makeBerlinDate(2026, 9, 20, 10), mood: .happy, spectrumMood: "amazing"),
            MoodEntry(date: makeBerlinDate(2026, 12, 17, 10), mood: .sleepy, spectrumMood: "calm")
        ]
        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .threeMonths, referenceDate: now, calendar: cal)
        let buckets = dataset.moodOverTimeBuckets()

        check(buckets.count >= 12 && buckets.count <= 15, "3M produces weekly buckets (\(buckets.count))")
        let totalInBuckets = buckets.reduce(0) { $0 + $1.totalCount }
        check(totalInBuckets == 2, "All 3M entries fall into weekly buckets without loss")
    }

    static func testOneYearMonthlyBuckets() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 17)
        let entries = [
            MoodEntry(date: makeBerlinDate(2025, 12, 20, 10), mood: .neutral),
            MoodEntry(date: makeBerlinDate(2026, 6, 15, 10), mood: .happy, customEmoji: "😍", spectrumMood: "happy"),
            MoodEntry(date: makeBerlinDate(2026, 12, 17, 10), mood: .sad, spectrumMood: "anxious")
        ]
        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .oneYear, referenceDate: now, calendar: cal)
        let buckets = dataset.moodOverTimeBuckets()

        check(buckets.count == 13, "1Y from Dec 17..Dec 17 spans 13 calendar month buckets (partial Dec 2025 + 11 full + partial Dec 2026)")
        let totalInBuckets = buckets.reduce(0) { $0 + $1.totalCount }
        check(totalInBuckets == 3, "All 1Y entries map into monthly buckets")
    }

    static func testStackedPercentagesAndStableOrder() {
        let cal = berlinCalendar
        let now = makeBerlinDate(2026, 12, 17, 17)
        let entries = [
            MoodEntry(date: now, mood: .angry, spectrumMood: "angry"),
            MoodEntry(date: now, mood: .happy, spectrumMood: "amazing"),
            MoodEntry(date: now, mood: .sad, spectrumMood: "anxious")
        ]
        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now, calendar: cal)
        let today = dataset.moodOverTimeBuckets().last!
        let cats = today.segments.map(\.category)

        check(cats == [.amazing, .anxious, .angry], "Segments follow stable SpectrumMoodCategory order")
        check(today.segments.first?.startPercent == 0, "First segment starts at 0%")
        check(today.segments.last?.endPercent == 100, "Last segment ends at 100%")
        check(today.segments.map(\.percentage).reduce(0, +) == 100, "Stacked percentages sum to 100%")
    }
}
