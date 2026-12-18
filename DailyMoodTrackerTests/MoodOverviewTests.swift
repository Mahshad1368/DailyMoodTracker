//
//  MoodOverviewTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 06: Mood Overview (8 categories, 100%-sum rounding, contributors, filtering)
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class MoodOverviewTests: XCTestCase {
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

    func testAll() {
        Self.passed = 0
        Self.failed = 0
        Self.testEmptyDataset()
        Self.testSingleMoodDataset()
        Self.testMixedLegacyAndV2EightCategories()
        Self.testCustomEmojiGroupingAndContributors()
        Self.testLargestRemainderRoundingTotals100()
        Self.testEqualFrequencyDeterministicOrder()
        Self.testDateRangeFiltering()

        print("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print("Mood Overview Test Summary: \(Self.passed) passed, \(Self.failed) failed")
        XCTAssertEqual(Self.failed, 0)
    }

    static func testEmptyDataset() {
        let dataset = AnalyticsPeriodDataset.build(from: [], range: .sevenDays)
        let overview = dataset.moodOverview()
        check(overview.totalCheckIns == 0, "Empty dataset totalCheckIns == 0")
        check(overview.daysLogged == 0, "Empty dataset daysLogged == 0")
        check(overview.categories.isEmpty, "Empty dataset hides all zero-count categories")
    }

    static func testSingleMoodDataset() {
        let now = Date()
        let entries = [
            MoodEntry(date: now, mood: .sad, spectrumMood: SpectrumMoodCategory.anxious.rawValue)
        ]
        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now)
        let overview = dataset.moodOverview()
        check(overview.categories.count == 1, "Single mood shows 1 category")
        check(overview.categories.first?.category == .anxious, "Single mood resolves to Anxious")
        check(overview.categories.first?.percentage == 100, "Single mood percentage == 100%")
    }

    static func testMixedLegacyAndV2EightCategories() {
        let now = Date()
        let entries = [
            // Legacy V1
            MoodEntry(date: now, mood: .happy),
            MoodEntry(date: now, mood: .sleepy),
            // V2 Spectrum
            MoodEntry(date: now, mood: .happy, customEmoji: "🤩", spectrumMood: "amazing"),
            MoodEntry(date: now, mood: .sleepy, customEmoji: "😌", spectrumMood: "calm"),
            MoodEntry(date: now, mood: .sad, customEmoji: "😰", spectrumMood: "anxious"),
            MoodEntry(date: now, mood: .angry, spectrumMood: "angry")
        ]
        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now)
        let overview = dataset.moodOverview()
        let categories = Set(overview.categories.map(\.category))

        check(overview.totalCheckIns == 6, "Mixed dataset totalCheckIns == 6")
        check(categories.contains(.happy) && categories.contains(.tired) && categories.contains(.amazing) && categories.contains(.calm) && categories.contains(.anxious) && categories.contains(.angry), "Supports distinct V1 & V2 categories simultaneously")
        check(!categories.contains(.neutral) && !categories.contains(.sad), "Zero-count categories are hidden")
        check(overview.categories.map(\.percentage).reduce(0, +) == 100, "Mixed dataset percentages sum to 100%")
    }

    static func testCustomEmojiGroupingAndContributors() {
        let now = Date()
        var entries: [MoodEntry] = []
        for _ in 0..<6 {
            entries.append(MoodEntry(date: now, mood: .happy, spectrumMood: "happy"))
        }
        for _ in 0..<5 {
            entries.append(MoodEntry(date: now, mood: .happy, customEmoji: "😍", spectrumMood: "happy", customMoodName: "In Love"))
        }
        for _ in 0..<3 {
            entries.append(MoodEntry(date: now, mood: .happy, customEmoji: "🥰", spectrumMood: "happy", customMoodName: "Loved"))
        }
        entries.append(MoodEntry(date: now, mood: .sad, spectrumMood: "sad"))

        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now)
        let overview = dataset.moodOverview()
        let happyStat = overview.categories.first!

        check(happyStat.category == .happy, "Highest frequency category is Happy")
        check(happyStat.count == 14, "Happy total count == 14")
        check(happyStat.contributors.count == 3, "Happy has 3 contributor moods")
        check(happyStat.contributors[0].name == "Happy" && happyStat.contributors[0].count == 6, "Contributor 1: Happy = 6")
        check(happyStat.contributors[1].name == "In Love" && happyStat.contributors[1].count == 5, "Contributor 2: In Love = 5")
        check(happyStat.contributors[2].name == "Loved" && happyStat.contributors[2].count == 3, "Contributor 3: Loved = 3")
    }

    static func testLargestRemainderRoundingTotals100() {
        let now = Date()
        // 3 equal entries -> 33.33% each -> 34 + 33 + 33 = 100%
        let threeEqual = [
            MoodEntry(date: now, mood: .happy, spectrumMood: "amazing"),
            MoodEntry(date: now, mood: .happy, spectrumMood: "happy"),
            MoodEntry(date: now, mood: .sad, spectrumMood: "sad")
        ]
        let sum3 = AnalyticsPeriodDataset.build(from: threeEqual, range: .sevenDays, referenceDate: now)
            .moodOverview().categories.map(\.percentage).reduce(0, +)
        check(sum3 == 100, "3 equal categories sum to 100% (\(sum3)%)")

        // 7 entries split 3/2/1/1
        let sevenSplit = [
            MoodEntry(date: now, mood: .happy, spectrumMood: "happy"),
            MoodEntry(date: now, mood: .happy, spectrumMood: "happy"),
            MoodEntry(date: now, mood: .happy, spectrumMood: "happy"),
            MoodEntry(date: now, mood: .neutral, spectrumMood: "neutral"),
            MoodEntry(date: now, mood: .neutral, spectrumMood: "neutral"),
            MoodEntry(date: now, mood: .sad, spectrumMood: "sad"),
            MoodEntry(date: now, mood: .angry, spectrumMood: "angry")
        ]
        let sum7 = AnalyticsPeriodDataset.build(from: sevenSplit, range: .sevenDays, referenceDate: now)
            .moodOverview().categories.map(\.percentage).reduce(0, +)
        check(sum7 == 100, "7-entry split sums to 100% (\(sum7)%)")
    }

    static func testEqualFrequencyDeterministicOrder() {
        let now = Date()
        let entries = [
            MoodEntry(date: now, mood: .angry, spectrumMood: "angry"),
            MoodEntry(date: now, mood: .happy, spectrumMood: "amazing")
        ]
        let cats = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now)
            .moodOverview().categories.map(\.category)
        check(cats == [.amazing, .angry], "Equal-frequency categories follow deterministic Spectrum order")
    }

    static func testDateRangeFiltering() {
        let cal = Calendar.current
        let now = Date()
        let tenDaysAgo = cal.date(byAdding: .day, value: -10, to: now)!
        let entries = [
            MoodEntry(date: now, mood: .happy, spectrumMood: "happy"),
            MoodEntry(date: tenDaysAgo, mood: .sad, spectrumMood: "sad")
        ]
        let ov7 = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays, referenceDate: now).moodOverview()
        let ov30 = AnalyticsPeriodDataset.build(from: entries, range: .thirtyDays, referenceDate: now).moodOverview()

        check(ov7.totalCheckIns == 1 && ov7.categories.count == 1, "7D excludes 10-day-old entry")
        check(ov30.totalCheckIns == 2 && ov30.categories.count == 2, "30D includes both entries")
    }
}
