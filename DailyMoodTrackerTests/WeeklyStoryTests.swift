//
//  WeeklyStoryTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Task 10: Weekly Story (6-slide generation, sparse/normal/high-frequency,
//  custom mood preservation, backend summary validation)
//

import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class WeeklyStoryTests: XCTestCase {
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

    func makeEntry(
        date: Date,
        mood: MoodType = .neutral,
        spectrum: SpectrumMoodCategory,
        customEmoji: String? = nil,
        tags: [MoodTag] = []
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
        calendar.locale = Locale(identifier: "en_US_POSIX")
        let refDate = makeDate(2026, 12, 17, hour: 18, calendar: calendar)

        // 1. Empty / sparse week -> only review & reflection slides
        let emptyReport = WeeklyStoryEngine.build(allEntries: [], userName: "Mahshad", referenceDate: refDate, calendar: calendar)
        check(emptyReport.slides.map(\.kind) == [.weekInReview, .reflection], "Empty week hides data slides and keeps Review + Reflection")
        check(emptyReport.slides[0].body.contains("Mahshad"), "Review slide personalizes with userName")

        // 2. Normal week without previous week -> Review, Check-ins, Emotional Mix, Reflection (no What Changed)
        let normalEntries = [
            makeEntry(date: makeDate(2026, 12, 15, hour: 10, calendar: calendar), spectrum: .calm, customEmoji: "🌿"),
            makeEntry(date: makeDate(2026, 12, 16, hour: 14, calendar: calendar), spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 17, hour: 11, calendar: calendar), spectrum: .calm, customEmoji: "🌿")
        ]
        let normalReport = WeeklyStoryEngine.build(allEntries: normalEntries, referenceDate: refDate, calendar: calendar)
        check(normalReport.entryCount == 3, "Normal week counts 3 check-ins")
        check(normalReport.distinctDaysCount == 3, "Normal week counts 3 distinct days")
        check(normalReport.distinctEmotionsCount == 2, "Normal week counts 2 distinct emotions (Calm + Happy)")
        check(normalReport.dominantCategory == .calm, "Custom mood 🌿 preserves Calm category")
        check(!normalReport.slides.contains(where: { $0.kind == .whatChanged }), "What Changed slide hidden when no previous week exists")

        // 3. High-frequency week with previous week + connections -> up to 6 slides
        var highFreqEntries: [MoodEntry] = []
        // Current week: 10 entries across 5 days, 7 Happy + 3 Calm, 6 with .exercise
        for i in 0..<10 {
            highFreqEntries.append(
                makeEntry(
                    date: makeDate(2026, 12, 13 + (i % 5), hour: 10 + (i / 5) * 4, calendar: calendar),
                    spectrum: i < 7 ? .happy : .calm,
                    tags: i < 6 ? [.exercise] : []
                )
            )
        }
        // Previous week: 6 entries, 1 Happy + 5 Tired
        for i in 0..<6 {
            highFreqEntries.append(
                makeEntry(
                    date: makeDate(2026, 12, 6 + (i % 4), hour: 12, calendar: calendar),
                    spectrum: i < 1 ? .happy : .tired
                )
            )
        }
        let highReport = WeeklyStoryEngine.build(allEntries: highFreqEntries, referenceDate: refDate, calendar: calendar)
        check(highReport.slides.count == 6, "High-frequency week generates all 6 slides")
        check(highReport.slides.contains(where: { $0.kind == .whatChanged }), "Includes What Changed slide")
        check(highReport.slides.contains(where: { $0.kind == .connections }), "Includes Mood Connections slide")

        // 4. Backend summary validation
        let matchingServer = WeeklyStoryResponse(
            headline: "Your Weekly Story",
            summary: "10 check-ins logged.",
            topMood: "happy",
            entryCount: 10
        )
        check(WeeklyStoryEngine.validateBackendSummary(matchingServer, against: highReport) != nil, "Valid matching server summary is accepted")

        let staleServerCount = WeeklyStoryResponse(
            headline: "Your Weekly Story",
            summary: "4 check-ins logged.",
            topMood: "happy",
            entryCount: 4
        )
        check(WeeklyStoryEngine.validateBackendSummary(staleServerCount, against: highReport) == nil, "Inconsistent server entryCount is rejected")

        let invalidServerMood = WeeklyStoryResponse(
            headline: "Your Weekly Story",
            summary: "Mostly angry.",
            topMood: "angry",
            entryCount: 10
        )
        check(WeeklyStoryEngine.validateBackendSummary(invalidServerMood, against: highReport) == nil, "Inconsistent server topMood is rejected")

        print("SUMMARY: \(passed) passed, \(failed) failed")
        XCTAssertEqual(failed, 0)
    }
}
