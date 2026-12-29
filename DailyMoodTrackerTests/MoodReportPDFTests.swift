//
//  MoodReportPDFTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for the redesigned print-friendly PDF Report: statistical
//  thresholds, time-of-day tie handling, non-causal observations, No data
//  gap preservation, selected reflections, user-written topics, RTL/language
//  independence, and fail-closed password protection.
//

import Foundation
import PDFKit
import XCTest
@testable import DailyMoodTracker

final class MoodReportPDFTests: XCTestCase {

    private func makeDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 10, calendar: Calendar) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = 0
        return calendar.date(from: comps)!
    }

    func testCustomDateRangeFilteringAndStats() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!

        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 10, calendar: cal)

        let entries: [MoodEntry] = [
            MoodEntry(date: makeDate(2026, 11, 30, hour: 23, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.sad.rawValue, note: "Before"),
            MoodEntry(date: makeDate(2026, 12, 1, hour: 8, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, note: "Start day", tags: [.coffee]),
            MoodEntry(date: makeDate(2026, 12, 5, hour: 15, calendar: cal), mood: .neutral, customEmoji: "🌿", spectrumMood: SpectrumMoodCategory.calm.rawValue, customMoodName: "Grounded", note: "Mid", tags: [.outdoors]),
            MoodEntry(date: makeDate(2026, 12, 10, hour: 21, calendar: cal), mood: .sleepy, note: "Legacy sleepy on end day"),
            MoodEntry(date: makeDate(2026, 12, 11, hour: 9, calendar: cal), mood: .angry, note: "After")
        ]

        let config = MoodReportConfiguration(
            startDate: start,
            endDate: end,
            mode: .summary,
            reportLanguage: .en,
            userName: "Alex",
            calendar: cal,
            locale: Locale(identifier: "en_US")
        )
        let stats = MoodReportStats.build(from: entries, config: config)

        XCTAssertEqual(stats.totalCheckIns, 3)
        XCTAssertEqual(stats.distinctDays, 3)
        XCTAssertEqual(stats.totalDaysInRange, 10)
        XCTAssertEqual(stats.coveragePercent, 30)
        XCTAssertEqual(stats.overview.categories.map(\.count).reduce(0, +), 3)
        XCTAssertTrue(stats.overview.categories.contains { $0.category == .tired })
        XCTAssertTrue(stats.overview.categories.contains { $0.category == .calm && $0.contributors.contains(where: { $0.emoji == "🌿" }) })
    }

    func testPeriodComparisonRequiresTenCheckInsAndFiveDaysInBothPeriods() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 11, calendar: cal)
        let end = makeDate(2026, 12, 20, calendar: cal)

        // Current period has 10 check-ins across 5 days, previous has only 3 check-ins across 3 days -> nil
        var entries: [MoodEntry] = []
        for day in 0..<5 {
            entries.append(MoodEntry(date: makeDate(2026, 12, 11 + day, hour: 9, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue))
            entries.append(MoodEntry(date: makeDate(2026, 12, 11 + day, hour: 18, calendar: cal), mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue))
        }
        for day in 1...3 {
            entries.append(MoodEntry(date: makeDate(2026, 12, day, hour: 10, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.sad.rawValue))
        }

        let config = MoodReportConfiguration(startDate: start, endDate: end, mode: .summary, reportLanguage: .en, calendar: cal)
        let insufficientStats = MoodReportStats.build(from: entries, config: config)
        XCTAssertNil(insufficientStats.periodComparison)

        // Now add 7 more previous-period check-ins across 5 distinct days -> comparison populates
        for day in 4...5 {
            for h in [9, 12, 15] {
                entries.append(MoodEntry(date: makeDate(2026, 12, day, hour: h, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.sad.rawValue))
            }
        }
        entries.append(MoodEntry(date: makeDate(2026, 12, 6, hour: 10, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.sad.rawValue))

        let sufficientStats = MoodReportStats.build(from: entries, config: config)
        XCTAssertNotNil(sufficientStats.periodComparison)
        XCTAssertEqual(sufficientStats.periodComparison?.previousCheckIns, 10)
        XCTAssertEqual(sufficientStats.periodComparison?.previousDistinctDays, 6)
        XCTAssertFalse(sufficientStats.periodComparison?.shifts.isEmpty ?? true)
    }

    func testTimeOfDayThresholdAndTieHandling() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 10, calendar: cal)

        var entries: [MoodEntry] = []
        // Morning: 6 entries across 3 days, 3 Happy + 3 Calm -> sufficient, tied!
        for d in 1...3 {
            entries.append(MoodEntry(date: makeDate(2026, 12, d, hour: 8, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue))
            entries.append(MoodEntry(date: makeDate(2026, 12, d, hour: 9, calendar: cal), mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue))
        }
        // Night: 5 entries on ONLY 2 days -> insufficient!
        for h in [0, 1, 2] {
            entries.append(MoodEntry(date: makeDate(2026, 12, 4, hour: h, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.anxious.rawValue))
        }
        entries.append(MoodEntry(date: makeDate(2026, 12, 5, hour: 1, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.anxious.rawValue))
        entries.append(MoodEntry(date: makeDate(2026, 12, 5, hour: 2, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.anxious.rawValue))

        let stats = MoodReportStats.build(
            from: entries,
            config: MoodReportConfiguration(startDate: start, endDate: end, mode: .summary, reportLanguage: .en, calendar: cal)
        )
        let morning = stats.timeOfDayStats.first { $0.slot == .morning }
        let night = stats.timeOfDayStats.first { $0.slot == .night }

        XCTAssertEqual(morning?.hasSufficientData, true)
        XCTAssertEqual(morning?.topCategories, [.happy, .calm])
        XCTAssertEqual(morning?.topPercentage, 50)
        XCTAssertEqual(night?.hasSufficientData, false)
    }

    func testNotableObservationsRespectThresholdsAndTagPrivacy() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 10, calendar: cal)

        var entries: [MoodEntry] = []
        // 6 evening entries across 4 days: 5 Anxious
        for d in 1...4 {
            entries.append(MoodEntry(date: makeDate(2026, 12, d, hour: 19, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.anxious.rawValue))
        }
        entries.append(MoodEntry(date: makeDate(2026, 12, 5, hour: 19, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.anxious.rawValue))
        entries.append(MoodEntry(date: makeDate(2026, 12, 6, hour: 19, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue))

        // 6 morning entries across 4 days: 5 Calm + Outdoors
        for d in 1...4 {
            entries.append(MoodEntry(date: makeDate(2026, 12, d, hour: 9, calendar: cal), mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue, tags: [.outdoors]))
        }
        entries.append(MoodEntry(date: makeDate(2026, 12, 5, hour: 9, calendar: cal), mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue, tags: [.outdoors]))
        entries.append(MoodEntry(date: makeDate(2026, 12, 6, hour: 9, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, tags: [.work]))

        let withTags = MoodReportStats.build(
            from: entries,
            config: MoodReportConfiguration(startDate: start, endDate: end, mode: .summary, reportLanguage: .en, includeTags: true, calendar: cal)
        )
        XCTAssertTrue(withTags.observations.contains { $0.contextKey.contains("tag_outdoors") })
        XCTAssertTrue(withTags.observations.contains { $0.contextKey.contains("time_evening") })
        XCTAssertLessThanOrEqual(withTags.observations.count, 3)

        let withoutTags = MoodReportStats.build(
            from: entries,
            config: MoodReportConfiguration(startDate: start, endDate: end, mode: .summary, reportLanguage: .en, includeTags: false, calendar: cal)
        )
        XCTAssertFalse(withoutTags.observations.contains { $0.contextKey.contains("tag_") })
    }

    func testTimeBucketsPreserveNoDataGaps() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 30, calendar: cal)

        let entries = [
            MoodEntry(date: makeDate(2026, 12, 2, hour: 10, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue),
            MoodEntry(date: makeDate(2026, 12, 29, hour: 10, calendar: cal), mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue)
        ]

        let stats = MoodReportStats.build(
            from: entries,
            config: MoodReportConfiguration(startDate: start, endDate: end, mode: .summary, reportLanguage: .en, calendar: cal)
        )
        XCTAssertEqual(stats.timeBuckets.count, 5)
        XCTAssertTrue(stats.timeBuckets.contains { $0.checkInCount == 0 })
    }

    func testSelectedReflectionsAndTopicsToDiscussInPDF() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 5, calendar: cal)

        let chosen = MoodEntry(date: makeDate(2026, 12, 2, hour: 19, calendar: cal), mood: .sad, spectrumMood: SpectrumMoodCategory.anxious.rawValue, note: "Chosen reflection marker")
        let ignored = MoodEntry(date: makeDate(2026, 12, 3, hour: 10, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, note: "Ignored reflection marker")

        let config = MoodReportConfiguration(
            startDate: start,
            endDate: end,
            mode: .summary,
            reportLanguage: .en,
            includeNotes: true,
            selectedReflectionIDs: [chosen.id],
            topicsToDiscuss: "User topic marker: Evening anxiety check-in",
            calendar: cal
        )
        let data = MoodReportPDFGenerator.generatePDF(allEntries: [chosen, ignored], config: config)
        let doc = PDFDocument(data: data)
        XCTAssertNotNil(doc)
        let fullText = (0..<(doc?.pageCount ?? 0)).compactMap { doc?.page(at: $0)?.string }.joined(separator: "\n")
        XCTAssertTrue(fullText.contains("Chosen reflection marker"))
        XCTAssertFalse(fullText.contains("Ignored reflection marker"))
        XCTAssertTrue(fullText.contains("User topic marker"))
    }

    func testIndependentLanguageAndRTLSupport() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 7, calendar: cal)
        let entry = MoodEntry(date: makeDate(2026, 12, 2, hour: 10, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, note: "یادداشت آزمایشی")

        for lang in [AppLanguage.en, .de, .fa] {
            let cfg = MoodReportConfiguration(startDate: start, endDate: end, mode: .summary, reportLanguage: lang)
            let data = MoodReportPDFGenerator.generatePDF(allEntries: [entry], config: cfg)
            XCTAssertTrue(data.count > 1000)
            XCTAssertNotNil(PDFDocument(data: data))
        }
    }

    func testPasswordProtectedPDFCreationAndUnlock() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 5, calendar: cal)
        let entry = MoodEntry(date: makeDate(2026, 12, 2, hour: 10, calendar: cal), mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, note: "Secret note")

        let cfg = MoodReportConfiguration(
            startDate: start,
            endDate: end,
            mode: .detailed,
            reportLanguage: .en,
            includeNotes: true,
            pdfPassword: "mood-2026-secret"
        )
        guard let url = MoodReportPDFGenerator.exportPDFFile(allEntries: [entry], config: cfg) else {
            XCTFail("Expected password-protected PDF file URL")
            return
        }
        defer { try? FileManager.default.removeItem(at: url) }

        let doc = PDFDocument(url: url)
        XCTAssertNotNil(doc)
        XCTAssertTrue(doc?.isLocked == true)
        XCTAssertFalse(doc?.unlock(withPassword: "wrong") == true)
        XCTAssertTrue(doc?.unlock(withPassword: "mood-2026-secret") == true)
    }

    func testNoBlankPagesInEnglishGermanOrPersianWithDense30DayData() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let start = makeDate(2026, 12, 1, calendar: cal)
        let end = makeDate(2026, 12, 30, calendar: cal)

        let allCategories = SpectrumMoodCategory.allCases
        var entries: [MoodEntry] = []
        // 60 days (previous 30d + current 30d) across all 8 mood categories + custom emoji + tags
        for offset in -30..<30 {
            let dayDate = cal.date(byAdding: .day, value: offset, to: start)!
            let cat = allCategories[(offset + 60) % allCategories.count]
            let e = MoodEntry(
                date: dayDate,
                mood: cat.v1MoodType,
                customEmoji: offset == 5 ? "🥰" : nil,
                spectrumMood: cat.rawValue,
                customMoodName: offset == 5 ? "Loved" : nil,
                note: offset == 10 ? "Dense period reflection note" : "",
                tags: offset % 2 == 0 ? [.outdoors, .coffee] : [.work]
            )
            entries.append(e)
        }
        let chosenIDs = Set(entries.filter { !$0.note.isEmpty }.map(\.id))

        for lang in [AppLanguage.en, .de, .fa] {
            let cfg = MoodReportConfiguration(
                startDate: start,
                endDate: end,
                mode: .summary,
                reportLanguage: lang,
                includeUserName: true,
                includeNotes: true,
                includeTags: true,
                selectedReflectionIDs: chosenIDs,
                topicsToDiscuss: "Evening anxiety patterns and rest",
                userName: "Alex",
                calendar: cal
            )
            let data = MoodReportPDFGenerator.generatePDF(allEntries: entries, config: cfg)
            guard let doc = PDFDocument(data: data) else {
                XCTFail("Expected valid PDF for \(lang.rawValue)")
                continue
            }
            XCTAssertGreaterThanOrEqual(doc.pageCount, 2, "Expected at least 2 pages for \(lang.rawValue)")
            for i in 0..<doc.pageCount {
                let pageText = doc.page(at: i)?.string ?? ""
                let nonEmptyLines = pageText
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                // Running header + footer is at most 2-3 lines; any real page has more than 3 lines
                XCTAssertGreaterThan(nonEmptyLines.count, 3, "Blank page detected at index \(i) for language \(lang.rawValue)")
            }
        }
    }
}
