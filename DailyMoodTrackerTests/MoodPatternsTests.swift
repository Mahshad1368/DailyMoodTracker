//
//  MoodPatternsTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for Your Patterns & PatternCopywriter:
//  sufficiency thresholds, unequal sample sizes (24/61 vs 0/8), single-day spikes,
//  all 8 mood categories, custom emoji history, strict supportingEntries filtering,
//  stable copy selection, reflection non-repetition, percentages/denominators, and en/de/fa copy.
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
        customEmoji: String? = nil,
        customMoodName: String? = nil,
        tags: [MoodTag] = []
    ) -> MoodEntry {
        MoodEntry(
            date: date,
            mood: mood,
            customEmoji: customEmoji,
            spectrumMood: spectrum.rawValue,
            customMoodName: customMoodName,
            note: "",
            tags: tags
        )
    }

    func testAll() {
        passed = 0
        failed = 0

        let originalLanguage = UserDefaults.standard.string(forKey: AppLanguage.storageKey)
        defer {
            if let originalLanguage {
                UserDefaults.standard.set(originalLanguage, forKey: AppLanguage.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AppLanguage.storageKey)
            }
        }
        UserDefaults.standard.set("en", forKey: AppLanguage.storageKey)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "en_US_POSIX")

        // 1. Time-of-day explicit boundaries
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 5, minute: 59, calendar: calendar), calendar: calendar) == .night, "05:59 is Night")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 6, minute: 0, calendar: calendar), calendar: calendar) == .morning, "06:00 is Morning")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 12, minute: 0, calendar: calendar), calendar: calendar) == .afternoon, "12:00 is Afternoon")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 18, minute: 0, calendar: calendar), calendar: calendar) == .evening, "18:00 is Evening")
        check(PatternTimeOfDay.from(date: makeDate(2026, 12, 17, hour: 22, minute: 0, calendar: calendar), calendar: calendar) == .night, "22:00 is Night")

        // 2. Empty & insufficient evidence (never forces a pattern)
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

        // Insufficient data copy check
        let insufficientCopy = PatternCopywriter.insufficientDataCopy()
        check(insufficientCopy.headline == "We're still getting to know each other", "Insufficient data copy headline matches")

        // 3. Time-of-day proportion vs raw count + strict supportingEntries + single-day spike protection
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
        check(timePattern?.metrics.first?.value == "8 of 10 (80%)", "Time-of-day metric shows accurate 8 of 10 (80%) denominator")
        check(
            timePattern?.supportingEntries.count == 8 &&
            timePattern?.supportingEntries.allSatisfy { $0.resolvedMood.spectrumCategory == .happy } == true,
            "Time-of-day supportingEntries only includes matching Happy entries from morning"
        )

        // Single-day category spike inside a multi-day slot should NOT trigger timeOfDay
        let singleDayCategorySpikeTime = [
            makeEntry(date: makeDate(2026, 12, 10, hour: 9, calendar: calendar), spectrum: .angry),
            makeEntry(date: makeDate(2026, 12, 10, hour: 10, calendar: calendar), spectrum: .angry),
            makeEntry(date: makeDate(2026, 12, 10, hour: 11, calendar: calendar), spectrum: .angry),
            makeEntry(date: makeDate(2026, 12, 11, hour: 9, calendar: calendar), spectrum: .neutral),
            makeEntry(date: makeDate(2026, 12, 12, hour: 9, calendar: calendar), spectrum: .neutral),
            makeEntry(date: makeDate(2026, 12, 10, hour: 14, calendar: calendar), spectrum: .neutral),
            makeEntry(date: makeDate(2026, 12, 11, hour: 14, calendar: calendar), spectrum: .neutral),
            makeEntry(date: makeDate(2026, 12, 12, hour: 14, calendar: calendar), spectrum: .neutral),
            makeEntry(date: makeDate(2026, 12, 13, hour: 14, calendar: calendar), spectrum: .neutral)
        ]
        let spikeTimePatterns = MoodPatternsEngine.analyze(
            currentEntries: singleDayCategorySpikeTime,
            previousEntries: [],
            range: .sevenDays,
            calendar: calendar
        )
        check(!spikeTimePatterns.contains(where: { $0.type == .timeOfDay && $0.accentCategory == .angry }), "Single-day mood spike in a time slot does not trigger timeOfDay for that mood")

        // 4. Day of week requires repeated weekdays & strict supportingEntries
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

        let repeatedMondayEntries = [
            makeEntry(date: makeDate(2026, 12, 7, hour: 9, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 7, hour: 14, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 14, hour: 9, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 14, hour: 14, calendar: calendar), spectrum: .neutral),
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
        check(weekdayPat != nil && weekdayPat?.headline.contains("Monday") == true, "Repeated Mondays trigger Monday pattern")
        check(
            weekdayPat?.supportingEntries.count == 3 &&
            weekdayPat?.supportingEntries.allSatisfy { $0.resolvedMood.spectrumCategory == .calm } == true,
            "Day-of-week supportingEntries excludes unrelated Neutral entry on Monday"
        )

        // 5. Unequal sample sizes (24/61 vs 0/8) & zero/sparse baseline safety
        let current61: [MoodEntry] = (0..<61).map { i in
            let day = 1 + (i % 20)
            let hour = (i % 2 == 0) ? 19 : 10
            return makeEntry(
                date: makeDate(2026, 12, day, hour: hour, calendar: calendar),
                mood: i < 24 ? .angry : .happy,
                spectrum: i < 24 ? .angry : .happy
            )
        }
        // 8 entries in previous period with 0 angry, 5 happy, 2 calm, 1 neutral -> angry is 24/61 vs 0/8 (suppressed!)
        let previous8: [MoodEntry] = [
            makeEntry(date: makeDate(2026, 11, 10, hour: 12, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 11, 10, hour: 15, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 11, 11, hour: 12, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 11, 11, hour: 15, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 11, 12, hour: 12, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 11, 12, hour: 15, calendar: calendar), mood: .sleepy, spectrum: .calm),
            makeEntry(date: makeDate(2026, 11, 13, hour: 12, calendar: calendar), mood: .sleepy, spectrum: .calm),
            makeEntry(date: makeDate(2026, 11, 13, hour: 15, calendar: calendar), mood: .neutral, spectrum: .neutral)
        ]
        let unequalPatterns = MoodPatternsEngine.analyze(
            currentEntries: current61,
            previousEntries: previous8,
            range: .thirtyDays,
            calendar: calendar
        )
        check(!unequalPatterns.contains(where: { $0.type == .periodChange }), "24/61 vs 0/8 suppresses misleading period-change comparison")
        check(!unequalPatterns.isEmpty, "Valid current-period patterns still surface when periodChange is suppressed")

        // Valid baseline (10+ previous entries across 5 days: 1 angry, 6 happy, 2 calm, 1 neutral) surfaces angry periodChange
        let validPrevPeriod: [MoodEntry] = [
            makeEntry(date: makeDate(2026, 12, 1, hour: 11, calendar: calendar), mood: .angry, spectrum: .angry),
            makeEntry(date: makeDate(2026, 12, 1, hour: 15, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 2, hour: 11, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 2, hour: 15, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 3, hour: 11, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 3, hour: 15, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 4, hour: 11, calendar: calendar), mood: .happy, spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 4, hour: 15, calendar: calendar), mood: .sleepy, spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 5, hour: 11, calendar: calendar), mood: .sleepy, spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 5, hour: 15, calendar: calendar), mood: .neutral, spectrum: .neutral)
        ]
        let validPeriodPatterns = MoodPatternsEngine.analyze(
            currentEntries: current61,
            previousEntries: validPrevPeriod,
            range: .thirtyDays,
            calendar: calendar
        )
        let periodPat = validPeriodPatterns.first(where: { $0.type == .periodChange })
        check(periodPat != nil, "Valid previous baseline (10 entries across 5 days) surfaces periodChange")
        check(
            periodPat?.supportingEntries.allSatisfy { $0.resolvedMood.spectrumCategory == .angry } == true &&
            periodPat?.supportingEntries.count == 24,
            "Period comparison supportingEntries ONLY includes matching Angry entries (never Happy)"
        )

        // 6. Emotional variety, activity association, non-duplicating excludedTags, reflection non-repetition & stability
        let varietyEntries: [MoodEntry] = [
            makeEntry(date: makeDate(2026, 12, 12, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 13, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 14, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 15, hour: 9, calendar: calendar), spectrum: .amazing, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 16, hour: 9, calendar: calendar), spectrum: .calm, tags: [.outdoors]),
            makeEntry(date: makeDate(2026, 12, 16, hour: 15, calendar: calendar), spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 17, hour: 15, calendar: calendar), spectrum: .calm),
            makeEntry(date: makeDate(2026, 12, 17, hour: 19, calendar: calendar), spectrum: .sad),
            makeEntry(date: makeDate(2026, 12, 17, hour: 20, calendar: calendar), spectrum: .anxious)
        ]
        let noExclude = MoodPatternsEngine.analyze(
            currentEntries: varietyEntries,
            previousEntries: validPrevPeriod,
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
        let activityPat = noExclude.first(where: { $0.type == .activityAssociation })
        check(activityPat != nil && activityPat?.headline.contains("Outdoors") == true, "Outdoors tag pattern detected when not excluded")
        check(
            activityPat?.supportingEntries.count == 4 &&
            activityPat?.supportingEntries.allSatisfy { $0.resolvedMood.spectrumCategory == .amazing } == true,
            "Activity association supportingEntries only includes matching Amazing entries"
        )

        // Reflection non-repetition across all returned insights
        let reflections = noExclude.map(\.reflection)
        check(Set(reflections).count == reflections.count, "Reflection questions are deduplicated across insights in the same batch")

        // Deterministic / stable copy selection across repeated calls
        let secondRun = MoodPatternsEngine.analyze(
            currentEntries: varietyEntries,
            previousEntries: validPrevPeriod,
            range: .sevenDays,
            calendar: calendar,
            excludedTags: []
        )
        let firstRun = MoodPatternsEngine.analyze(
            currentEntries: varietyEntries,
            previousEntries: validPrevPeriod,
            range: .sevenDays,
            calendar: calendar,
            excludedTags: []
        )
        check(
            firstRun.map(\.headline) == secondRun.map(\.headline) &&
            firstRun.map(\.reflection) == secondRun.map(\.reflection),
            "Copy selection is deterministic across repeated calls"
        )

        // Excluded tags & maxObservations cap
        let withExclude = MoodPatternsEngine.analyze(
            currentEntries: varietyEntries,
            previousEntries: validPrevPeriod,
            range: .sevenDays,
            calendar: calendar,
            excludedTags: [.outdoors]
        )
        check(!withExclude.contains(where: { $0.type == .activityAssociation }), "Excluded Mood Connections tags are not duplicated in Your Patterns")
        check(withExclude.count <= 3, "Default maxObservations caps output at 3")

        // 7. Custom emoji history preserves exact custom emoji
        let customEntries = (0..<6).map { i in
            makeEntry(
                date: makeDate(2026, 12, 10 + (i % 4), hour: 18, calendar: calendar),
                mood: .happy,
                spectrum: .happy,
                customEmoji: "🥹",
                customMoodName: "Touched"
            )
        }
        let customPatterns = MoodPatternsEngine.analyze(
            currentEntries: customEntries,
            previousEntries: validPrevPeriod,
            range: .thirtyDays,
            calendar: calendar
        )
        if let customPeriod = customPatterns.first(where: { $0.type == .periodChange }) {
            check(customPeriod.iconEmoji == "🥹", "Custom emoji history preserves exact custom emoji instead of substituting category emoji")
        } else {
            check(false, "Custom emoji history surfaces periodChange pattern")
        }

        // 8. All 8 mood categories & en / de / fa copy verification (no technical jargon)
        let forbiddenTerms = ["Period Comparison", "Supporting Data", "raw count", "percentage-point", "در ثبت‌های شما بیشتر ظاهر شد"]
        for lang in ["en", "de", "fa"] {
            UserDefaults.standard.set(lang, forKey: AppLanguage.storageKey)
            for category in SpectrumMoodCategory.allCases {
                let signal = MoodPatternSignal(
                    id: "period-\(category.rawValue)-up",
                    type: .periodChange,
                    payload: .periodChange(
                        category: category,
                        currentCount: 4,
                        currentTotal: 10,
                        currentPct: 40,
                        previousCount: 1,
                        previousTotal: 10,
                        previousPct: 10,
                        isIncrease: true,
                        distinctDays: 4
                    ),
                    accentCategory: category,
                    iconEmoji: category.emoji,
                    supportingEntries: [],
                    distinctDaysCount: 4,
                    dateRangeStart: makeDate(2026, 12, 10, calendar: calendar),
                    dateRangeEnd: makeDate(2026, 12, 17, calendar: calendar),
                    priorityScore: 50
                )
                let obs = PatternCopywriter.composeBatch(signals: [signal]).first!
                let combined = "\(obs.headline) \(obs.description) \(obs.reflection)"
                let hasForbidden = forbiddenTerms.contains { combined.contains($0) }
                check(!obs.headline.isEmpty && !obs.description.isEmpty && !obs.reflection.isEmpty && !hasForbidden, "Valid \(lang) copy for \(category.rawValue)")
            }
        }

        print("SUMMARY: \(passed) passed, \(failed) failed")
        XCTAssertEqual(failed, 0)
    }

    func testAllPatternPayloadsAllLanguages() {
        let originalLanguage = UserDefaults.standard.string(forKey: AppLanguage.storageKey)
        defer {
            if let originalLanguage {
                UserDefaults.standard.set(originalLanguage, forKey: AppLanguage.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AppLanguage.storageKey)
            }
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        let startDate = makeDate(2026, 12, 10, calendar: calendar)
        let endDate = makeDate(2026, 12, 17, calendar: calendar)

        for lang in ["en", "de", "fa"] {
            UserDefaults.standard.set(lang, forKey: AppLanguage.storageKey)

            for category in SpectrumMoodCategory.allCases {
                let signals: [MoodPatternSignal] = [
                    MoodPatternSignal(
                        id: "period-up-\(category.rawValue)",
                        type: .periodChange,
                        payload: .periodChange(
                            category: category,
                            currentCount: 4,
                            currentTotal: 10,
                            currentPct: 40,
                            previousCount: 1,
                            previousTotal: 10,
                            previousPct: 10,
                            isIncrease: true,
                            distinctDays: 4
                        ),
                        accentCategory: category,
                        iconEmoji: category.emoji,
                        supportingEntries: [],
                        distinctDaysCount: 4,
                        dateRangeStart: startDate,
                        dateRangeEnd: endDate,
                        priorityScore: 50
                    ),
                    MoodPatternSignal(
                        id: "period-down-\(category.rawValue)",
                        type: .periodChange,
                        payload: .periodChange(
                            category: category,
                            currentCount: 1,
                            currentTotal: 10,
                            currentPct: 10,
                            previousCount: 4,
                            previousTotal: 10,
                            previousPct: 40,
                            isIncrease: false,
                            distinctDays: 4
                        ),
                        accentCategory: category,
                        iconEmoji: category.emoji,
                        supportingEntries: [],
                        distinctDaysCount: 4,
                        dateRangeStart: startDate,
                        dateRangeEnd: endDate,
                        priorityScore: 50
                    ),
                    MoodPatternSignal(
                        id: "time-\(category.rawValue)",
                        type: .timeOfDay,
                        payload: .timeOfDay(
                            category: category,
                            highSlot: .morning,
                            lowSlot: .evening,
                            highCount: 4,
                            highTotal: 10,
                            highPct: 40,
                            lowCount: 1,
                            lowTotal: 10,
                            lowPct: 10,
                            distinctDays: 4
                        ),
                        accentCategory: category,
                        iconEmoji: category.emoji,
                        supportingEntries: [],
                        distinctDaysCount: 4,
                        dateRangeStart: startDate,
                        dateRangeEnd: endDate,
                        priorityScore: 60
                    ),
                    MoodPatternSignal(
                        id: "weekday-\(category.rawValue)",
                        type: .dayOfWeek,
                        payload: .dayOfWeek(
                            category: category,
                            weekday: 2,
                            weekdayName: "Monday",
                            targetCount: 4,
                            targetTotal: 10,
                            targetPct: 40,
                            otherCount: 1,
                            otherTotal: 10,
                            otherPct: 10,
                            repeatedDays: 3
                        ),
                        accentCategory: category,
                        iconEmoji: category.emoji,
                        supportingEntries: [],
                        distinctDaysCount: 3,
                        dateRangeStart: startDate,
                        dateRangeEnd: endDate,
                        priorityScore: 55
                    ),
                    MoodPatternSignal(
                        id: "activity-\(category.rawValue)",
                        type: .activityAssociation,
                        payload: .activityAssociation(
                            tag: .exercise,
                            category: category,
                            count: 4,
                            total: 10,
                            pct: 40,
                            distinctDays: 4
                        ),
                        accentCategory: category,
                        iconEmoji: category.emoji,
                        supportingEntries: [],
                        distinctDaysCount: 4,
                        dateRangeStart: startDate,
                        dateRangeEnd: endDate,
                        priorityScore: 58
                    )
                ]

                let observations = PatternCopywriter.composeBatch(signals: signals)
                XCTAssertEqual(observations.count, signals.count, "Expected all observations for \(lang) / \(category.rawValue)")

                for obs in observations {
                    XCTAssertFalse(obs.headline.isEmpty, "Empty headline for \(obs.id) in \(lang)")
                    XCTAssertFalse(obs.previewSummary.isEmpty, "Empty previewSummary for \(obs.id) in \(lang)")
                    XCTAssertFalse(obs.description.isEmpty, "Empty description for \(obs.id) in \(lang)")
                    XCTAssertFalse(obs.reflection.isEmpty, "Empty reflection for \(obs.id) in \(lang)")
                }

                if lang == "de", let timeObs = observations.first(where: { $0.id == "time-\(category.rawValue)" }) {
                    XCTAssertTrue(timeObs.description.contains("am Morgen"), "Missing 'am Morgen' in de timeOfDay description for \(category.rawValue)")
                    XCTAssertTrue(timeObs.description.contains("am Abend"), "Missing 'am Abend' in de timeOfDay description for \(category.rawValue)")
                    XCTAssertTrue(timeObs.description.contains("4"), "Missing '4' in de timeOfDay description for \(category.rawValue)")
                }
            }

            let varietyConfigs: [(String, [SpectrumMoodCategory], AnalyticsDateRange)] = [
                ("variety-1-7d", [.calm], .sevenDays),
                ("variety-1-30d", [.calm], .thirtyDays),
                ("variety-2-7d", [.happy, .calm], .sevenDays),
                ("variety-2-30d", [.happy, .calm], .thirtyDays),
                ("variety-4-7d", [.amazing, .happy, .calm, .tired], .sevenDays),
                ("variety-4-30d", [.amazing, .happy, .calm, .tired], .thirtyDays)
            ]

            for (id, categories, range) in varietyConfigs {
                let signal = MoodPatternSignal(
                    id: id,
                    type: .emotionalVariety,
                    payload: .emotionalVariety(
                        categories: categories,
                        categoryCounts: categories.map { ($0, 3) },
                        totalEntries: categories.count * 3,
                        distinctDays: 5,
                        range: range
                    ),
                    accentCategory: categories.first,
                    iconEmoji: categories.first?.emoji,
                    supportingEntries: [],
                    distinctDaysCount: 5,
                    dateRangeStart: startDate,
                    dateRangeEnd: endDate,
                    priorityScore: 40
                )
                let obs = PatternCopywriter.composeBatch(signals: [signal])
                XCTAssertEqual(obs.count, 1)
                if let first = obs.first {
                    XCTAssertFalse(first.headline.isEmpty, "Empty variety headline for \(id) in \(lang)")
                    XCTAssertFalse(first.previewSummary.isEmpty, "Empty variety previewSummary for \(id) in \(lang)")
                    XCTAssertFalse(first.description.isEmpty, "Empty variety description for \(id) in \(lang)")
                    XCTAssertFalse(first.reflection.isEmpty, "Empty variety reflection for \(id) in \(lang)")
                }
            }
        }
    }
}
