//
//  MoodConnectionsTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 08: Mood Connections (descriptive associations, sufficiency tiers, comparisons)
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class MoodConnectionsTests: XCTestCase {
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
        comp.minute = 0
        return calendar.date(from: comp)!
    }

    func makeEntry(
        date: Date,
        mood: MoodType = .neutral,
        spectrum: SpectrumMoodCategory,
        customEmoji: String? = nil,
        tags: [MoodTag]
    ) -> MoodEntry {
        MoodEntry(
            date: date,
            mood: mood,
            customEmoji: customEmoji,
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
        let refDate = makeDate(2026, 12, 17, hour: 18, calendar: calendar)

        // 1. Empty dataset
        let empty = MoodConnectionsAnalyzer.analyze(entries: [], calendar: calendar)
        check(empty.isEmpty, "Empty dataset returns empty connections")

        // 2. Sparse data (1-4 entries -> countOnly, no dominant mood)
        let sparseEntries = (0..<4).map { i in
            makeEntry(
                date: makeDate(2026, 12, 17 - i, calendar: calendar),
                mood: .happy,
                spectrum: .calm,
                tags: [.exercise]
            )
        }
        let sparse = MoodConnectionsAnalyzer.analyze(entries: sparseEntries, calendar: calendar)
        check(sparse.count == 1, "Sparse dataset returns 1 connection")
        check(sparse[0].sufficiencyTier == .countOnly, "4 entries -> countOnly tier")
        check(sparse[0].primaryCategory == nil, "countOnly hides dominant mood")
        check(sparse[0].dominantDisplayText == nil, "countOnly hides dominant display text")

        // 3. Descriptive frequency (5-9 entries -> descriptiveFrequency, no comparison wording)
        let freqEntries = (0..<6).map { i in
            makeEntry(
                date: makeDate(2026, 12, 17 - i, calendar: calendar),
                mood: .neutral,
                spectrum: i < 4 ? .calm : .happy,
                tags: [.outdoors]
            )
        }
        let freq = MoodConnectionsAnalyzer.analyze(entries: freqEntries, calendar: calendar)
        check(freq[0].sufficiencyTier == .descriptiveFrequency, "6 entries -> descriptiveFrequency tier")
        check(freq[0].primaryCategory == .calm, "Most frequent mood is Calm (4/6)")
        check(!freq[0].descriptiveSummaryText.contains("compared with"), "descriptiveFrequency avoids comparative conclusion")

        // 4. 10+ entries across < 5 distinct days -> stays descriptiveFrequency
        let sameDayEntries = (0..<10).map { i in
            makeEntry(
                date: makeDate(2026, 12, 17 - (i % 3), hour: 8 + (i % 10), calendar: calendar),
                mood: .neutral,
                spectrum: .anxious,
                tags: [.work]
            )
        }
        let sameDay = MoodConnectionsAnalyzer.analyze(entries: sameDayEntries, calendar: calendar)
        check(sameDay[0].distinctDaysCount == 3, "Distinct days counted accurately (3)")
        check(sameDay[0].sufficiencyTier == .descriptiveFrequency, "10 entries on 3 days stays descriptiveFrequency")

        // 5. 10+ entries across 5+ days WITH sufficient comparison group -> descriptiveComparison
        var compEntries: [MoodEntry] = []
        // 10 Exercise entries across 6 days: 7 Calm (70%), 3 Happy (30%)
        for i in 0..<10 {
            compEntries.append(
                makeEntry(
                    date: makeDate(2026, 12, 17 - (i % 6), hour: 10 + (i / 6), calendar: calendar),
                    mood: .neutral,
                    spectrum: i < 7 ? .calm : .happy,
                    customEmoji: "🏃",
                    tags: [.exercise]
                )
            )
        }
        // 12 non-Exercise entries across 6 days: 3 Calm (25%), 9 Tired (75%)
        for i in 0..<12 {
            compEntries.append(
                makeEntry(
                    date: makeDate(2026, 12, 17 - (i % 6), hour: 15 + (i / 6), calendar: calendar),
                    mood: .neutral,
                    spectrum: i < 3 ? .calm : .tired,
                    tags: [.sleep]
                )
            )
        }
        let comp = MoodConnectionsAnalyzer.analyze(entries: compEntries, calendar: calendar)
        let exerciseStat = comp.first(where: { $0.tag == .exercise })!
        check(exerciseStat.sufficiencyTier == .descriptiveComparison, "Sufficient tag + comparison group -> descriptiveComparison")
        check(exerciseStat.comparisonEntriesCount == 12, "Comparison group has 12 entries without Exercise")
        check(exerciseStat.comparisonDistinctDaysCount == 6, "Comparison group spans 6 distinct days")
        let calmStat = exerciseStat.distribution.first(where: { $0.category == .calm })!
        check(calmStat.count == 7 && calmStat.percentage == 70, "Exercise Calm is 7/10 (70%)")
        check(calmStat.comparisonPercentage == 25, "Without Exercise Calm is 3/12 (25%)")
        check(exerciseStat.descriptiveSummaryText.contains("without this tag"), "Summary uses 'without this tag' wording")
        let lowerSummary = exerciseStat.descriptiveSummaryText.lowercased()
        check(
            !lowerSummary.contains("causes") && !lowerSummary.contains("improves") && !lowerSummary.contains("worsens") && !lowerSummary.contains("guarantees"),
            "Summary avoids causal claims"
        )

        // 6. Multiple tags & duplicate tag deduplication + ranking not by Happy%
        let multiTagEntries: [MoodEntry] = (0..<6).map { i in
            makeEntry(
                date: makeDate(2026, 12, 17 - i, calendar: calendar),
                mood: .sad,
                spectrum: .sad,
                tags: [.coffee, .coffee, .work] // duplicate .coffee on one entry
            )
        } + (0..<5).map { i in
            makeEntry(
                date: makeDate(2026, 12, 17 - i, hour: 16, calendar: calendar),
                mood: .happy,
                spectrum: .happy,
                tags: [.music] // 100% Happy, but fewer entries (5 < 6)
            )
        }
        let multi = MoodConnectionsAnalyzer.analyze(entries: multiTagEntries, calendar: calendar)
        let coffeeStat = multi.first(where: { $0.tag == .coffee })!
        check(coffeeStat.entryCount == 6, "Duplicate tag on same entry is not double-counted")
        check(multi.first?.tag != .music, "Ranking is not by Happy percentage alone (6 entries > 5 100% Happy entries)")

        // 7. Ties in dominant mood
        let tieEntries = (0..<6).map { i in
            makeEntry(
                date: makeDate(2026, 12, 17 - i, calendar: calendar),
                mood: .neutral,
                spectrum: i < 3 ? .calm : .happy,
                tags: [.relax]
            )
        }
        let tie = MoodConnectionsAnalyzer.analyze(entries: tieEntries, calendar: calendar)
        check(tie[0].hasTie, "3 Calm + 3 Happy produces a tie")
        check(tie[0].dominantCategories == [.happy, .calm], "Tied categories preserve SpectrumMoodCategory order")

        // 8. Date range filtering & custom thresholds
        let oldEntry = makeEntry(
            date: makeDate(2026, 11, 1, calendar: calendar),
            mood: .angry,
            spectrum: .angry,
            tags: [.creative]
        )
        let recentEntry = makeEntry(
            date: makeDate(2026, 12, 16, calendar: calendar),
            mood: .neutral,
            spectrum: .calm,
            tags: [.relax]
        )
        let dataset7D = AnalyticsPeriodDataset.build(
            from: [oldEntry, recentEntry],
            range: .sevenDays,
            referenceDate: refDate,
            calendar: calendar
        )
        let conns7D = dataset7D.moodConnections()
        check(conns7D.count == 1 && conns7D[0].tag == .relax, "7D date filtering excludes November entry")

        let customThreshold = MoodConnectionThresholds(
            minimumFrequencyEntries: 1,
            minimumComparisonEntries: 1,
            minimumComparisonDistinctDays: 1,
            minimumOtherEntriesForComparison: 1,
            minimumOtherDistinctDaysForComparison: 1
        )
        let dataset3M = AnalyticsPeriodDataset.build(
            from: [oldEntry, recentEntry],
            range: .threeMonths,
            referenceDate: refDate,
            calendar: calendar
        )
        let customConns = dataset3M.moodConnections(thresholds: customThreshold)
        check(customConns.count == 2 && customConns.allSatisfy { $0.sufficiencyTier == .descriptiveComparison }, "Configurable thresholds control sufficiency tiers")

        print("SUMMARY: \(passed) passed, \(failed) failed")
        XCTAssertEqual(failed, 0)
    }
}
