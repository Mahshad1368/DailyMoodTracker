//
//  WeeklyStoryTests.swift
//  DailyMoodTrackerTests
//
//  Unit tests for 3-Slide Weekly Story & Collectible Shareable Recap Cards
//

import Foundation
import SwiftUI
import UIKit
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
        id: UUID = UUID(),
        date: Date,
        mood: MoodType = .neutral,
        spectrum: SpectrumMoodCategory? = nil,
        customEmoji: String? = nil,
        note: String = "",
        tags: [MoodTag] = [],
        photoFileName: String? = nil,
        audioFileName: String? = nil,
        photoData: Data? = nil,
        audioData: Data? = nil
    ) -> MoodEntry {
        MoodEntry(
            id: id,
            date: date,
            mood: mood,
            customEmoji: customEmoji,
            spectrumMood: spectrum?.rawValue,
            note: note,
            tags: tags,
            photoFileName: photoFileName,
            audioFileName: audioFileName,
            photoData: photoData,
            audioData: audioData
        )
    }

    @MainActor
    func testAll() {
        passed = 0
        failed = 0

        let previousLang = UserDefaults.standard.string(forKey: AppLanguage.storageKey)
        UserDefaults.standard.set("en", forKey: AppLanguage.storageKey)
        defer {
            if let previousLang {
                UserDefaults.standard.set(previousLang, forKey: AppLanguage.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AppLanguage.storageKey)
            }
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        let refDate = makeDate(2026, 12, 17, hour: 18, calendar: calendar)

        // 1. Empty week -> 1 slide (feelingOfWeek)
        let emptyReport = WeeklyStoryEngine.build(allEntries: [], userName: "Mahshad", referenceDate: refDate, calendar: calendar)
        check(emptyReport.slides.map(\.kind) == [.feelingOfWeek], "Empty week shows only feelingOfWeek opening slide")
        check(emptyReport.slides[0].title.contains("Mahshad"), "Opening slide personalizes with userName")
        check(emptyReport.slides[0].distribution.isEmpty, "Slide 1 never includes charts or percentage tables")

        // Default "User" name is ignored
        let defaultUserReport = WeeklyStoryEngine.build(allEntries: [], userName: "User", referenceDate: refDate, calendar: calendar)
        check(!defaultUserReport.slides[0].title.contains("User"), "Default 'User' placeholder is not shown in greeting")

        // 2. Single-entry & no-memory week -> 2 slides (feelingOfWeek + shareableRecap)
        let singleEntry = [makeEntry(date: makeDate(2026, 12, 17, hour: 10, calendar: calendar), spectrum: .calm)]
        let singleReport = WeeklyStoryEngine.build(allEntries: singleEntry, referenceDate: refDate, calendar: calendar)
        check(singleReport.slides.map(\.kind) == [.feelingOfWeek, .shareableRecap], "Week without memory has 2 slides")
        check(singleReport.slides.last?.title == "Your week in one frame", "Final slide uses 'Your week in one frame'")

        let singleDayEntries = [
            makeEntry(date: makeDate(2026, 12, 17, hour: 9, calendar: calendar), spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 17, hour: 14, calendar: calendar), spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 17, hour: 20, calendar: calendar), spectrum: .calm)
        ]
        let singleDayReport = WeeklyStoryEngine.build(allEntries: singleDayEntries, referenceDate: refDate, calendar: calendar)
        check(singleDayReport.distinctDaysCount == 1, "Single-day dataset reports 1 distinct day")
        check(singleDayReport.slides.count == 2, "Single-day dataset without memory has 2 slides")

        // 3. Normal week + custom emoji preservation
        let normalEntries = [
            makeEntry(date: makeDate(2026, 12, 15, hour: 10, calendar: calendar), spectrum: .calm, customEmoji: "🌿"),
            makeEntry(date: makeDate(2026, 12, 16, hour: 14, calendar: calendar), spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 17, hour: 11, calendar: calendar), spectrum: .calm, customEmoji: "🌿")
        ]
        let normalReport = WeeklyStoryEngine.build(allEntries: normalEntries, referenceDate: refDate, calendar: calendar)
        check(normalReport.entryCount == 3, "Normal week counts 3 check-ins")
        check(normalReport.distinctDaysCount == 3, "Normal week counts 3 distinct days")
        check(normalReport.distinctEmotionsCount == 2, "Normal week counts 2 distinct emotions")
        check(normalReport.dominantCategory == .calm, "Custom mood 🌿 preserves Calm category")
        check(normalReport.dominantDisplayEmoji == "🌿", "Custom emoji 🌿 is preserved instead of category emoji")

        // 4. V1 legacy mood resolution (no spectrumMood)
        let v1Entries = [
            makeEntry(date: makeDate(2026, 12, 15, hour: 9, calendar: calendar), mood: .sleepy, spectrum: nil),
            makeEntry(date: makeDate(2026, 12, 16, hour: 9, calendar: calendar), mood: .sleepy, spectrum: nil),
            makeEntry(date: makeDate(2026, 12, 17, hour: 9, calendar: calendar), mood: .happy, spectrum: nil)
        ]
        let v1Report = WeeklyStoryEngine.build(allEntries: v1Entries, referenceDate: refDate, calendar: calendar)
        check(v1Report.dominantCategory == .tired, "V1 .sleepy resolves to .tired")

        // 5. All 8 moods -> deterministic theme & distinct Share Card headline vs Slide 1
        var shareHeadlines = Set<String>()
        for cat in SpectrumMoodCategory.allCases {
            let entries = [
                makeEntry(date: makeDate(2026, 12, 15, hour: 10, calendar: calendar), spectrum: cat),
                makeEntry(date: makeDate(2026, 12, 16, hour: 10, calendar: calendar), spectrum: cat),
                makeEntry(date: makeDate(2026, 12, 17, hour: 10, calendar: calendar), spectrum: cat)
            ]
            let r1 = WeeklyStoryEngine.build(allEntries: entries, referenceDate: refDate, calendar: calendar)
            check(r1.theme == WeeklyStoryTheme(category: cat), "Theme matches dominant category \(cat.rawValue)")
            check(r1.shareHeadline != r1.slides[0].title, "Share card copy for \(cat.rawValue) is distinct from Slide 1")
            shareHeadlines.insert(r1.shareHeadline)
        }
        check(shareHeadlines.count == 8, "All 8 mood themes have distinct first-person Share Card headlines")

        // 6. Ties & mixed emotional variety
        let tiedEntries = [
            makeEntry(date: makeDate(2026, 12, 15, hour: 10, calendar: calendar), spectrum: .happy),
            makeEntry(date: makeDate(2026, 12, 16, hour: 10, calendar: calendar), spectrum: .calm)
        ]
        let tiedReport = WeeklyStoryEngine.build(allEntries: tiedEntries, referenceDate: refDate, calendar: calendar)
        check(tiedReport.theme == .mixed, "Exact tie resolves to .mixed theme")
        check(tiedReport.shareHeadline == "A week of many feelings.", "Mixed theme uses 'A week of many feelings.'")

        // 7. High-frequency week with memory -> maximum 3 slides
        var highFreqEntries: [MoodEntry] = []
        for i in 0..<10 {
            highFreqEntries.append(
                makeEntry(
                    date: makeDate(2026, 12, 13 + (i % 5), hour: 10 + (i / 5) * 4, calendar: calendar),
                    spectrum: i < 7 ? .happy : .calm,
                    note: i == 0 ? "Morning walk felt refreshing" : "",
                    tags: i < 6 ? [.exercise] : [],
                    photoData: i == 0 ? Data([0x01, 0x02]) : nil
                )
            )
        }
        let highReport = WeeklyStoryEngine.build(allEntries: highFreqEntries, referenceDate: refDate, calendar: calendar)
        check(highReport.slides.map(\.kind) == [.feelingOfWeek, .memoryFromWeek, .shareableRecap], "High-frequency week with memory has max 3 slides")

        // 8. Memory selection ranking: photo+note > photo > audio > longest note (excluding Watch auto-note)
        let watchOnly = makeEntry(date: makeDate(2026, 12, 17, hour: 15, calendar: calendar), spectrum: .calm, note: "Logged from Apple Watch")
        check(WeeklyStoryEngine.selectMemoryEntry(from: [watchOnly]) == nil, "Watch auto-note is excluded from memory selection")

        let longNote = makeEntry(date: makeDate(2026, 12, 16, hour: 10, calendar: calendar), spectrum: .calm, note: "A very thoughtful reflection about my afternoon.")
        let shortNote = makeEntry(date: makeDate(2026, 12, 17, hour: 10, calendar: calendar), spectrum: .calm, note: "Short")
        check(WeeklyStoryEngine.selectMemoryEntry(from: [shortNote, longNote])?.id == longNote.id, "Longest note wins among note-only entries")

        let audioOnly = makeEntry(date: makeDate(2026, 12, 14, hour: 10, calendar: calendar), spectrum: .calm, audioFileName: "missing_audio.m4a")
        check(WeeklyStoryEngine.selectMemoryEntry(from: [longNote, audioOnly])?.id == audioOnly.id, "Audio outranks note-only")

        let photoOnly = makeEntry(date: makeDate(2026, 12, 13, hour: 10, calendar: calendar), spectrum: .calm, photoFileName: "missing_photo.jpg")
        check(WeeklyStoryEngine.selectMemoryEntry(from: [audioOnly, photoOnly])?.id == photoOnly.id, "Photo outranks audio")

        let photoAndNote = makeEntry(date: makeDate(2026, 12, 12, hour: 10, calendar: calendar), spectrum: .calm, note: "Sunset", photoFileName: "sunset.jpg")
        check(WeeklyStoryEngine.selectMemoryEntry(from: [photoOnly, photoAndNote])?.id == photoAndNote.id, "Photo+note outranks photo-only")

        // 9. Share Card Families (3 families, deterministic by weekIdentifier)
        check(WeeklyShareCardFamily.allCases.count == 3, "Three collectible Share Card families exist")
        let famA = WeeklyShareCardFamily.deterministic(for: "2026-W51")
        let famB = WeeklyShareCardFamily.deterministic(for: "2026-W51")
        check(famA == famB, "Share Card family selection is deterministic for same weekIdentifier")
        let observedFamilies = Set((1...20).map { WeeklyShareCardFamily.deterministic(for: "2026-W\($0)") })
        check(observedFamilies.count == 3, "All 3 Share Card families are reachable across weeks")

        // 10. Share Card Privacy Mode & exact 1080x1920 Export + EN/FA PNG rendering
        let sevenDayEntries = (0..<7).map { offset in
            makeEntry(date: makeDate(2026, 12, 11 + offset, hour: 11, calendar: calendar), spectrum: offset % 2 == 0 ? .calm : .happy)
        }
        let sevenDayReport = WeeklyStoryEngine.build(allEntries: sevenDayEntries, referenceDate: refDate, calendar: calendar)
        let shareModel = WeeklyShareCardModel.from(report: sevenDayReport)

        if let enImage = WeeklyShareCardRenderer.renderImage(model: shareModel, isPrivacyMode: false, isDark: false) {
            let pxW = Int(enImage.size.width * enImage.scale)
            let pxH = Int(enImage.size.height * enImage.scale)
            check(pxW == 1080 && pxH == 1920, "EN Share Card exports at exact 1080x1920 px (got \(pxW)x\(pxH))")
            if let data = enImage.pngData() {
                try? data.write(to: URL(fileURLWithPath: "/tmp/share_card_v2_en.png"))
            }
        } else {
            check(false, "EN Share Card rendered")
        }

        // Language switching (DE + FA)
        UserDefaults.standard.set("de", forKey: AppLanguage.storageKey)
        let deReport = WeeklyStoryEngine.build(allEntries: sevenDayEntries, userName: "Mahshad", referenceDate: refDate, calendar: calendar)
        check(deReport.slides.last?.title == "Deine Woche in einem Bild", "DE localization applies to final slide")

        UserDefaults.standard.set("fa", forKey: AppLanguage.storageKey)
        let faReport = WeeklyStoryEngine.build(allEntries: sevenDayEntries, userName: "مهشاد", referenceDate: refDate, calendar: calendar)
        check(faReport.slides[0].title.contains("مهشاد"), "FA localization applies to opening slide")
        check(faReport.slides.last?.title == "هفته‌ات در یک قاب", "FA localization applies to final slide")
        let faShareModel = WeeklyShareCardModel.from(report: faReport)
        if let faImage = WeeklyShareCardRenderer.renderImage(model: faShareModel, isPrivacyMode: false, isDark: true) {
            let pxW = Int(faImage.size.width * faImage.scale)
            let pxH = Int(faImage.size.height * faImage.scale)
            check(pxW == 1080 && pxH == 1920, "FA Share Card exports at exact 1080x1920 px (got \(pxW)x\(pxH))")
            if let data = faImage.pngData() {
                try? data.write(to: URL(fileURLWithPath: "/tmp/share_card_v2_fa.png"))
            }
        } else {
            check(false, "FA Share Card rendered")
        }

        // Privacy mode render check
        UserDefaults.standard.set("en", forKey: AppLanguage.storageKey)
        let privacyImage = WeeklyShareCardRenderer.renderImage(model: shareModel, isPrivacyMode: true, isDark: false)
        check(privacyImage != nil && Int(privacyImage!.size.width * privacyImage!.scale) == 1080, "Privacy Mode share card renders at 1080px width")

        print("SUMMARY: \(passed) passed, \(failed) failed")
        XCTAssertEqual(failed, 0)
    }
}
