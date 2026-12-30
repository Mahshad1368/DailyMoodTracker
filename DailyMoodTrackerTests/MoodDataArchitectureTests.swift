//
//  MoodDataArchitectureTests.swift
//  DailyMoodTrackerTests
//
//  Automated tests for Task 01: Mood Data Architecture & V1 Compatibility
//

import CloudKit
import Foundation
import SwiftUI
import XCTest
@testable import DailyMoodTracker

final class MoodDataArchitectureTests: XCTestCase {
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
        Self.testDecodingRepresentativeV1Entries()
        Self.testSavingAndReloadingAllEightV2Moods()
        Self.testCustomMoodCategoryChangeDoesNotReclassifyHistory()
        Self.testCustomMoodDeletionPreservesHistory()
        Self.testAngryFollowedByCustomHappyEmoji()
        Self.testSavingCustomEmojiWithoutPreviousSelection()
        Self.testEditingExistingEntry()
        Self.testClearCustomFieldsOnMoodChange()
        Self.testDisplayEmojiAndDisplayColorResolution()
        Self.testLocalPersistenceRoundTrips()
        Self.testCloudSerializationRoundTrips()
        Self.testUnknownOrMissingOptionalFields()
        Self.testNotificationBackgroundSaveWhenDataManagerIsNil()
        Self.testV1AppGroupUpgradeAndInlineMediaMigration()
        Self.testV1LegacyStandardUserDefaultsMigration()
        Self.testV1UpgradedDataWorksAcrossV2AnalyticsStoryAndPDF()
        Self.testDeleteAllEntriesClearsSharedAndStandardDefaults()

        print("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print("Test Summary: \(Self.passed) passed, \(Self.failed) failed")
        XCTAssertEqual(Self.failed, 0)
    }

    // 1. Decoding representative V1 entries
    static func testDecodingRepresentativeV1Entries() {
        let v1JSON = """
        [
          {
            "id": "11111111-1111-1111-1111-111111111111",
            "date": 700000000,
            "mood": "happy",
            "note": "V1 happy day",
            "tags": ["exercise"]
          },
          {
            "id": "22222222-2222-2222-2222-222222222222",
            "date": 700003600,
            "mood": "sleepy",
            "note": "V1 sleepy night"
          }
        ]
        """.data(using: .utf8)!

        let decoded = try? JSONDecoder().decode([MoodEntry].self, from: v1JSON)
        check(decoded?.count == 2, "V1 JSON decodes 2 entries")
        if let first = decoded?.first, let second = decoded?.last {
            check(first.spectrumMood == nil && first.customEmoji == nil, "V1 entry has nil V2 optional fields")
            check(first.resolvedMood.isLegacyV1 == true, "V1 entry marked as isLegacyV1")
            check(first.resolvedMood.displayName == "Happy", "V1 happy displayName preserved")
            check(second.resolvedMood.displayName == "Sleepy", "V1 sleepy displayName preserved without rewriting")
            check(second.tags.isEmpty, "V1 entry missing tags defaults to empty array")
        }
    }

    // 2. Saving and reloading all eight V2 moods
    static func testSavingAndReloadingAllEightV2Moods() {
        let entries: [MoodEntry] = SpectrumMood.allCases.map { sm in
            MoodEntry(
                mood: sm.mappedMoodType,
                customEmoji: sm.storageCustomEmoji,
                spectrumMood: sm.rawValue,
                customMoodName: nil,
                customColorHex: sm.defaultHex,
                customShape: sm.shapeType.rawValue,
                note: "Testing \(sm.name)"
            )
        }

        let data = try! JSONEncoder().encode(entries)
        let reloaded = try! JSONDecoder().decode([MoodEntry].self, from: data)
        check(reloaded.count == 8, "All 8 V2 Spectrum moods encode & reload")
        for (idx, sm) in SpectrumMood.allCases.enumerated() {
            let resolved = reloaded[idx].resolvedMood
            check(resolved.spectrumCategory.rawValue == sm.rawValue, "V2 mood \(sm.name) retains exact spectrumCategory")
            check(resolved.v1Mood == sm.mappedMoodType, "V2 mood \(sm.name) preserves V1 MoodType")
            check(resolved.displayEmoji == sm.emoji, "V2 mood \(sm.name) displays \(sm.emoji)")
        }
    }

    // 3. Custom mood category change does not silently reclassify historical entries
    static func testCustomMoodCategoryChangeDoesNotReclassifyHistory() {
        let profileV1 = CustomMoodProfile(
            emoji: "😍",
            name: "In Love",
            colorHex: "E26D8A",
            shapeType: .lovedHeart,
            spectrumMoodRaw: SpectrumMood.happy.rawValue
        )
        let savedEntry = MoodEntry(
            mood: profileV1.baseMood,
            customEmoji: profileV1.emoji,
            spectrumMood: profileV1.baseSpectrumMood.rawValue,
            customMoodName: profileV1.name,
            customColorHex: profileV1.colorHex,
            customShape: profileV1.shapeType.rawValue,
            note: "Saved when Happy"
        )

        // Later user changes 😍 category to Amazing
        MoodThemeManager.shared.saveCustomProfile(CustomMoodProfile(
            emoji: "😍",
            name: "Obsessed",
            colorHex: "F2C14E",
            shapeType: .amazingBlossom,
            spectrumMoodRaw: SpectrumMood.amazing.rawValue
        ))

        let resolved = savedEntry.resolvedMood
        check(resolved.spectrumCategory == .happy, "Historical entry keeps original Happy category after profile edit")
        check(resolved.displayName == "In Love", "Historical entry keeps original customMoodName snapshot")
        check(resolved.colorHex == "E26D8A", "Historical entry keeps original colorHex snapshot")
    }

    // 4. Custom mood deletion preserves historical entries
    static func testCustomMoodDeletionPreservesHistory() {
        let entry = MoodEntry(
            mood: .sad,
            customEmoji: "💔",
            spectrumMood: SpectrumMoodCategory.sad.rawValue,
            customMoodName: "Heartbreak",
            customColorHex: "5C92D1",
            customShape: MoodShapeType.sadTeardrop.rawValue,
            note: "Tough day"
        )
        let data = try! JSONEncoder().encode(entry)
        // Simulate deleting custom emoji from UserDefaults
        UserDefaults.standard.removeObject(forKey: "savedCustomEmojis")

        let reloaded = try! JSONDecoder().decode(MoodEntry.self, from: data)
        let resolved = reloaded.resolvedMood
        check(resolved.displayEmoji == "💔", "Deleted custom emoji still renders on historical entry")
        check(resolved.spectrumCategory == .sad, "Deleted custom emoji still resolves to Sad")
        check(resolved.displayName == "Heartbreak", "Deleted custom emoji retains saved name")
    }

    // 5. Angry followed by a custom Happy emoji
    static func testAngryFollowedByCustomHappyEmoji() {
        var selectedMood: MoodType? = SpectrumMood.angry.mappedMoodType
        var customEmoji: String? = nil

        // User changes mind and taps 😍 custom emoji
        let profile = CustomMoodProfile.defaultProfile(for: "😍")
        customEmoji = profile.emoji
        selectedMood = profile.baseMood

        check(selectedMood == .happy, "Custom 😍 overrides previous Angry selection with Happy")
        check(customEmoji == "😍", "Custom 😍 emoji is active")
        check(profile.baseSpectrumMood == .happy, "Custom 😍 baseSpectrumMood is Happy")
    }

    // 6. Saving a custom emoji without a previous selection
    static func testSavingCustomEmojiWithoutPreviousSelection() {
        let crying = CustomMoodProfile.defaultProfile(for: "😭")
        let party = CustomMoodProfile.defaultProfile(for: "🥳")
        let mindblown = CustomMoodProfile.defaultProfile(for: "🤯")
        let tired = CustomMoodProfile.defaultProfile(for: "🥱")

        check(crying.baseSpectrumMood == .sad && crying.baseMood == .sad, "😭 defaults to Sad, not Neutral")
        check(party.baseSpectrumMood == .amazing && party.baseMood == .happy, "🥳 defaults to Amazing/Happy, not Neutral")
        check(mindblown.baseSpectrumMood == .anxious && mindblown.baseMood == .sad, "🤯 defaults to Anxious/Sad, not Neutral")
        check(tired.baseSpectrumMood == .tired && tired.baseMood == .sleepy, "🥱 defaults to Tired/Sleepy, not Neutral")
    }

    // 7. Editing an existing entry
    static func testEditingExistingEntry() {
        let original = MoodEntry(
            mood: .sad,
            customEmoji: "😔",
            spectrumMood: SpectrumMoodCategory.sad.rawValue,
            note: "Initial note",
            tags: [.work]
        )
        let manager = DataManager()
        manager.entries = [original]
        manager.updateEntry(
            original,
            mood: .happy,
            spectrumMood: SpectrumMoodCategory.calm.rawValue,
            note: "Updated note",
            tags: [.relax]
        )
        let updated = manager.entries.first!
        check(updated.id == original.id, "Edited entry preserves UUID")
        check(updated.date == original.date, "Edited entry preserves timestamp")
        check(updated.mood == .happy, "Edited entry updates MoodType")
        check(updated.resolvedMood.spectrumCategory == .calm, "Edited entry updates spectrumCategory")
        check(updated.note == "Updated note", "Edited entry updates note")
    }

    // 8. Local persistence round trips
    static func testLocalPersistenceRoundTrips() {
        let entry = MoodEntry(
            mood: .sad,
            customEmoji: "😰",
            spectrumMood: SpectrumMoodCategory.anxious.rawValue,
            customMoodName: "Nervous",
            customColorHex: "9B6FC7",
            customShape: MoodShapeType.anxiousWavy.rawValue,
            note: "Before presentation",
            tags: [.work, .coffee]
        )
        let encoded = try! JSONEncoder().encode([entry])
        let key = "test_roundtrip_entries"
        UserDefaults.standard.set(encoded, forKey: key)
        let raw = UserDefaults.standard.data(forKey: key)!
        let decoded = try! JSONDecoder().decode([MoodEntry].self, from: raw)
        UserDefaults.standard.removeObject(forKey: key)

        let item = decoded.first!
        check(item.id == entry.id, "Local persistence round trip preserves id")
        check(item.spectrumMood == "anxious", "Local persistence round trip preserves spectrumMood")
        check(item.customMoodName == "Nervous", "Local persistence round trip preserves customMoodName")
        check(item.customColorHex == "9B6FC7", "Local persistence round trip preserves customColorHex")
        check(item.customShape == MoodShapeType.anxiousWavy.rawValue, "Local persistence round trip preserves customShape")
    }

    // 9. Cloud serialization round trips (CloudKit CKRecord)
    static func testCloudSerializationRoundTrips() {
        let zoneID = CKRecordZone.ID(zoneName: "MoodFlexPrivateZone", ownerName: CKCurrentUserDefaultName)
        let entry = MoodEntry(
            id: UUID(),
            date: Date(timeIntervalSince1970: 1_765_983_600),
            mood: .happy,
            customEmoji: "😍",
            spectrumMood: "happy",
            customMoodName: "In Love",
            customColorHex: "E26D8A",
            customShape: "loved_heart",
            note: "Cloud test",
            tags: [.family]
        )
        let record = CloudKitSyncService.makeRecord(from: entry, zoneID: zoneID)
        let decoded = CloudKitSyncService.makeEntry(from: record, persistAssets: false)
        check(decoded?.id == entry.id, "CloudKit V2 round trip preserves id")
        check(decoded?.customMoodName == "In Love", "CloudKit V2 round trip preserves customMoodName")
        check(decoded?.spectrumMood == "happy", "CloudKit V2 round trip preserves spectrumMood")

        // Legacy V1 record without V2 fields
        let legacyID = CKRecord.ID(recordName: "33333333-3333-3333-3333-333333333333", zoneID: zoneID)
        let legacyRecord = CKRecord(recordType: "MoodEntry", recordID: legacyID)
        legacyRecord["date"] = Date(timeIntervalSince1970: 1_733_047_200) as CKRecordValue
        legacyRecord["mood"] = "neutral" as CKRecordValue
        legacyRecord["note"] = "Legacy cloud row" as CKRecordValue
        let legacyDecoded = CloudKitSyncService.makeEntry(from: legacyRecord, persistAssets: false)
        check(legacyDecoded != nil && legacyDecoded?.spectrumMood == nil, "Legacy CloudKit record without V2 fields decodes cleanly")
    }

    // 10. Unknown or missing optional fields
    static func testUnknownOrMissingOptionalFields() {
        let unknownEntry = MoodEntry(
            mood: .sad,
            customEmoji: nil,
            spectrumMood: "future_unknown_mood_v99",
            note: "Future mood"
        )
        let resolved = unknownEntry.resolvedMood
        check(resolved.v1Mood == .sad, "Unknown spectrumMood falls back safely to V1 MoodType")
        check(resolved.spectrumCategory == .sad, "Unknown spectrumMood maps safely via legacy V1 fallback")
        check(resolved.displayName == "Sad", "Unknown spectrumMood uses safe fallback displayName")
    }

    // 11. Clearing stale custom metadata when changing mood category on edit
    static func testClearCustomFieldsOnMoodChange() {
        let original = MoodEntry(
            mood: .happy,
            customEmoji: "🌸",
            spectrumMood: SpectrumMoodCategory.happy.rawValue,
            customMoodName: "Blossoming",
            customColorHex: "FF6B8B",
            customShape: MoodShapeType.happyCloud.rawValue,
            note: "Spring walk",
            tags: [.outdoors]
        )
        let manager = DataManager()
        manager.entries = [original]

        // Editing only note/tags without changing mood preserves custom fields
        manager.updateEntry(
            original,
            mood: original.mood,
            spectrumMood: original.spectrumMood,
            note: "Edited note only",
            tags: [.outdoors, .relax]
        )
        let noteOnly = manager.entries.first!
        check(noteOnly.customEmoji == "🌸", "Editing note/tags without mood change preserves customEmoji")
        check(noteOnly.customMoodName == "Blossoming", "Editing note/tags without mood change preserves customMoodName")
        check(noteOnly.customColorHex == "FF6B8B", "Editing note/tags without mood change preserves customColorHex")

        // Changing mood category with clearCustomFields: true clears stale custom fields
        manager.updateEntry(
            noteOnly,
            mood: SpectrumMoodCategory.anxious.v1MoodType,
            spectrumMood: SpectrumMoodCategory.anxious.rawValue,
            clearCustomFields: true,
            note: "Changed mood",
            tags: [.work]
        )
        let moodChanged = manager.entries.first!
        check(moodChanged.customEmoji == nil, "Changing mood clears customEmoji")
        check(moodChanged.customMoodName == nil, "Changing mood clears customMoodName")
        check(moodChanged.customColorHex == nil, "Changing mood clears customColorHex")
        check(moodChanged.customShape == nil, "Changing mood clears customShape")
        check(moodChanged.resolvedMood.spectrumCategory == .anxious, "Changing mood updates spectrumCategory to anxious")
        check(moodChanged.resolvedMood.displayName == "Anxious", "Changing mood updates displayName to Anxious")
        check(moodChanged.displayEmoji == "😰", "Changing mood updates displayEmoji to 😰")
    }

    // 12. MoodEntry.displayEmoji and ResolvedMood.displayColor resolution
    static func testDisplayEmojiAndDisplayColorResolution() {
        let amazing = MoodEntry(mood: .happy, spectrumMood: SpectrumMoodCategory.amazing.rawValue)
        check(amazing.displayEmoji == "🤩", "Amazing V2 entry displays 🤩 instead of V1 😊")
        check(amazing.resolvedMood.displayColor == SpectrumMoodCategory.amazing.mutedAccentColor, "Amazing V2 entry uses amazing mutedAccentColor")

        let calm = MoodEntry(mood: .sleepy, spectrumMood: SpectrumMoodCategory.calm.rawValue)
        check(calm.displayEmoji == "😌", "Calm V2 entry displays 😌 instead of V1 😴")

        let custom = MoodEntry(
            mood: .happy,
            customEmoji: "🦋",
            spectrumMood: SpectrumMoodCategory.calm.rawValue,
            customMoodName: "Free",
            customColorHex: "7FA89E"
        )
        check(custom.displayEmoji == "🦋", "Custom entry displays customEmoji")
        check(custom.resolvedMood.displayColor == Color(hex: "7FA89E"), "Custom entry uses customColorHex for displayColor")

        let legacyV1 = MoodEntry(mood: .sleepy, customEmoji: nil, spectrumMood: nil)
        check(legacyV1.displayEmoji == MoodType.sleepy.emoji, "Legacy V1 entry displays V1 mood emoji")
        check(legacyV1.resolvedMood.displayColor == MoodType.sleepy.color, "Legacy V1 entry uses V1 mood color")
    }

    // 13. Notification background save when DataManager is nil (locked-phone / terminated wake)
    static func testNotificationBackgroundSaveWhenDataManagerIsNil() {
        let suiteName = "test.moodflex.notification.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suiteName)!
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let manager = NotificationManager()
        let handledCore = manager.handleMoodActionIdentifier("MOOD_happy", defaults: testDefaults)
        let handledCustom = manager.handleMoodActionIdentifier("CUSTOM_🥳", defaults: testDefaults)

        check(handledCore, "MOOD_happy action identifier handled with nil DataManager")
        check(handledCustom, "CUSTOM_🥳 action identifier handled with nil DataManager")

        let rawData = testDefaults.data(forKey: NotificationManager.entriesKey)
        check(rawData != nil, "Background notification save wrote moodEntries data")

        if let data = rawData,
           let entries = try? JSONDecoder().decode([MoodEntry].self, from: data) {
            check(entries.count == 2, "Background notification save persisted 2 MoodEntry items")
            // Newest entry is prepended at index 0
            let customEntry = entries[0]
            let coreEntry = entries[1]

            check(customEntry.customEmoji == "🥳", "Background custom entry preserves customEmoji 🥳")
            check(customEntry.resolvedMood.spectrumCategory == .amazing, "Background custom 🥳 resolves to Amazing category")
            check(customEntry.customColorHex != nil, "Background custom entry preserves customColorHex")
            check(customEntry.customShape != nil, "Background custom entry preserves customShape")

            check(coreEntry.mood == .happy, "Background core entry preserves MoodType.happy")
            check(coreEntry.resolvedMood.spectrumCategory == .happy, "Background core entry resolves to Happy category")
        } else {
            check(false, "Failed to decode persisted MoodEntry items from test UserDefaults")
        }
    }

    // 14. V1 App Group upgrade + inline photo/audio migration to MediaStorage
    static func testV1AppGroupUpgradeAndInlineMediaMigration() {
        let sharedSuite = "test.moodflex.v1upgrade.shared.\(UUID().uuidString)"
        let standardSuite = "test.moodflex.v1upgrade.standard.\(UUID().uuidString)"
        let sharedDefaults = UserDefaults(suiteName: sharedSuite)!
        let standardDefaults = UserDefaults(suiteName: standardSuite)!
        var createdFiles: [String] = []
        defer {
            for file in createdFiles { MediaStorage.delete(fileName: file) }
            sharedDefaults.removePersistentDomain(forName: sharedSuite)
            standardDefaults.removePersistentDomain(forName: standardSuite)
        }

        let photoBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02, 0x03])
        let audioBytes = Data([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70])
        let now = Date().timeIntervalSinceReferenceDate
        let v1Entries: [[String: Any]] = [
            [
                "id": "A1111111-1111-1111-1111-111111111111",
                "date": now - 400,
                "mood": "happy",
                "note": "Morning sun",
                "photoData": photoBytes.base64EncodedString(),
                "audioData": audioBytes.base64EncodedString(),
                "audioDuration": 12.5
            ],
            ["id": "A2222222-2222-2222-2222-222222222222", "date": now - 300, "mood": "neutral", "note": "Calm walk"],
            ["id": "A3333333-3333-3333-3333-333333333333", "date": now - 200, "mood": "sad", "note": "Rainy afternoon"],
            ["id": "A4444444-4444-4444-4444-444444444444", "date": now - 100, "mood": "angry", "note": "Traffic delay"],
            ["id": "A5555555-5555-5555-5555-555555555555", "date": now - 50, "mood": "sleepy", "note": "Ready for bed"]
        ]

        guard let rawJSON = try? JSONSerialization.data(withJSONObject: v1Entries) else {
            check(false, "Failed to encode V1 fixture JSON")
            return
        }
        sharedDefaults.set(rawJSON, forKey: "moodEntries")

        let manager = DataManager(sharedDefaults: sharedDefaults, standardDefaults: standardDefaults, enableCloudSync: false)
        check(manager.entries.count == 5, "V1 App Group upgrade loads all 5 entries")

        if let firstMediaEntry = manager.entries.first(where: { $0.id == UUID(uuidString: "A1111111-1111-1111-1111-111111111111") }) {
            if let pf = firstMediaEntry.photoFileName { createdFiles.append(pf) }
            if let af = firstMediaEntry.audioFileName { createdFiles.append(af) }
            check(firstMediaEntry.photoFileName != nil, "Inline V1 photoData migrated to MediaStorage file")
            check(firstMediaEntry.audioFileName != nil, "Inline V1 audioData migrated to MediaStorage file")
            check(firstMediaEntry.photoData == nil, "Inline photoData cleared after MediaStorage migration")
            check(firstMediaEntry.audioData == nil, "Inline audioData cleared after MediaStorage migration")
            check(firstMediaEntry.resolvedPhotoData == photoBytes, "Migrated photo bytes match original V1 photoData")
            check(firstMediaEntry.resolvedAudioData == audioBytes, "Migrated audio bytes match original V1 audioData")
            check(firstMediaEntry.audioDuration == 12.5, "V1 audioDuration preserved")
        } else {
            check(false, "Missing V1 entry with media attachments")
        }

        if let sleepyEntry = manager.entries.first(where: { $0.mood == .sleepy }) {
            check(sleepyEntry.resolvedMood.spectrumCategory == .tired, "V1 .sleepy resolves to V2 .tired")
        } else {
            check(false, "Missing V1 .sleepy entry")
        }

        // Reload with a fresh DataManager to verify persisted V2 migration
        let reloaded = DataManager(sharedDefaults: sharedDefaults, standardDefaults: standardDefaults, enableCloudSync: false)
        check(reloaded.entries.count == 5, "Reloaded DataManager preserves all 5 upgraded entries")
        check(reloaded.entries.first(where: { $0.note == "Morning sun" })?.resolvedPhotoData == photoBytes, "Reloaded entry still loads migrated photo")
    }

    // 15. V1 legacy UserDefaults.standard -> App Group migration
    static func testV1LegacyStandardUserDefaultsMigration() {
        let sharedSuite = "test.moodflex.v1std.shared.\(UUID().uuidString)"
        let standardSuite = "test.moodflex.v1std.standard.\(UUID().uuidString)"
        let sharedDefaults = UserDefaults(suiteName: sharedSuite)!
        let standardDefaults = UserDefaults(suiteName: standardSuite)!
        defer {
            sharedDefaults.removePersistentDomain(forName: sharedSuite)
            standardDefaults.removePersistentDomain(forName: standardSuite)
        }

        let now = Date().timeIntervalSinceReferenceDate
        let legacyV1: [[String: Any]] = [
            ["id": "B1111111-1111-1111-1111-111111111111", "date": now - 10, "mood": "happy", "note": "From standard defaults"],
            ["id": "B2222222-2222-2222-2222-222222222222", "date": now - 5, "mood": "sleepy", "note": "Night note"]
        ]
        guard let rawJSON = try? JSONSerialization.data(withJSONObject: legacyV1) else {
            check(false, "Failed to encode standard defaults V1 fixture")
            return
        }
        standardDefaults.set(rawJSON, forKey: "moodEntries")

        let manager = DataManager(sharedDefaults: sharedDefaults, standardDefaults: standardDefaults, enableCloudSync: false)
        check(manager.entries.count == 2, "Standard UserDefaults V1 entries migrated into DataManager")
        check(sharedDefaults.data(forKey: "moodEntries") != nil, "Migrated entries written to shared App Group defaults")
    }

    // 16. Upgraded V1 entries work cleanly across V2 Analytics, Weekly Story, and PDF export
    static func testV1UpgradedDataWorksAcrossV2AnalyticsStoryAndPDF() {
        let cal = AppLanguage.currentCalendar
        let today = cal.startOfDay(for: Date())
        let entries: [MoodEntry] = [
            MoodEntry(date: today, mood: .happy, note: "Great start"),
            MoodEntry(date: cal.date(byAdding: .day, value: -1, to: today)!, mood: .sleepy, note: "Tired evening"),
            MoodEntry(date: cal.date(byAdding: .day, value: -2, to: today)!, mood: .sad, note: "Missed walk"),
            MoodEntry(date: cal.date(byAdding: .day, value: -3, to: today)!, mood: .neutral, note: "Steady day"),
            MoodEntry(date: cal.date(byAdding: .day, value: -4, to: today)!, mood: .angry, note: "Busy commute")
        ]

        let dataset = AnalyticsPeriodDataset.build(from: entries, range: .sevenDays)
        check(dataset.entryCount == 5, "Analytics dataset counts all 5 V1 entries")
        let overview = dataset.moodOverview()
        check(overview.categories.contains(where: { $0.category == .tired && $0.count == 1 }), "V1 .sleepy appears as .tired in Mood Overview")

        let story = WeeklyStoryEngine.build(allEntries: entries)
        check(!story.slides.isEmpty, "WeeklyStoryEngine generates slides from V1 entries")

        let config = MoodReportConfiguration(
            startDate: cal.date(byAdding: .day, value: -6, to: today)!,
            endDate: today,
            mode: .summary,
            reportLanguage: .en,
            includeUserName: false,
            includeNotes: true,
            includeTags: true,
            includeSessionNotesSpace: false,
            userName: "Test"
        )
        let pdfData = MoodReportPDFGenerator.generatePDF(allEntries: entries, config: config)
        check(pdfData.count > 1000, "PDF generator produces valid output for V1 entries")
        check(String(data: pdfData.prefix(5), encoding: .ascii) == "%PDF-", "PDF output starts with %PDF-")
    }

    // 17. deleteAllEntries clears entries, shared defaults, and standard defaults
    static func testDeleteAllEntriesClearsSharedAndStandardDefaults() {
        let sharedSuite = "test.moodflex.deleteall.shared.\(UUID().uuidString)"
        let standardSuite = "test.moodflex.deleteall.standard.\(UUID().uuidString)"
        let sharedDefaults = UserDefaults(suiteName: sharedSuite)!
        let standardDefaults = UserDefaults(suiteName: standardSuite)!
        defer {
            sharedDefaults.removePersistentDomain(forName: sharedSuite)
            standardDefaults.removePersistentDomain(forName: standardSuite)
        }

        let sample = [MoodEntry(mood: .happy, note: "To be deleted")]
        let encoded = try! JSONEncoder().encode(sample)
        sharedDefaults.set(encoded, forKey: "moodEntries")
        standardDefaults.set(encoded, forKey: "moodEntries")

        let manager = DataManager(sharedDefaults: sharedDefaults, standardDefaults: standardDefaults, enableCloudSync: false)
        check(manager.entries.count == 1, "Initial entry loaded before deleteAllEntries")

        manager.deleteAllEntries()
        check(manager.entries.isEmpty, "deleteAllEntries clears in-memory entries")
        check(sharedDefaults.data(forKey: "moodEntries") == nil, "deleteAllEntries clears shared App Group defaults")
        check(standardDefaults.data(forKey: "moodEntries") == nil, "deleteAllEntries clears standard defaults")

        let reloaded = DataManager(sharedDefaults: sharedDefaults, standardDefaults: standardDefaults, enableCloudSync: false)
        check(reloaded.entries.isEmpty, "Fresh DataManager after deleteAllEntries stays empty")
    }
}

// MARK: - Cloud Sync Resilience & Concurrency Tests
final class CloudSyncTests: XCTestCase {

    private final class MockCloudSyncClient: CloudSyncClient {
        private let lock = NSLock()
        var isOnline = true
        var pushSucceeds = true
        var deleteSucceeds = true
        var stripV2FieldsOnPull = false
        var pullDelayNs: UInt64 = 0
        var remoteEntries: [UUID: MoodEntry] = [:]
        var deletedIDsLog: [UUID] = []
        var onPullStarted: (() -> Void)?

        func pushEntries(_ entries: [MoodEntry]) async -> Bool {
            let canPush = lock.withLock { isOnline && pushSucceeds }
            guard canPush else { return false }
            lock.withLock {
                for entry in entries {
                    remoteEntries[entry.id] = entry
                }
            }
            return true
        }

        func pullEntries() async -> [MoodEntry]? {
            let cb = lock.withLock { onPullStarted }
            cb?()
            let delay = lock.withLock { pullDelayNs }
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            return lock.withLock {
                guard isOnline else { return nil }
                return remoteEntries.values.map { entry in
                    guard stripV2FieldsOnPull else { return entry }
                    return MoodEntry(
                        id: entry.id,
                        date: entry.date,
                        mood: entry.mood,
                        customEmoji: entry.customEmoji,
                        spectrumMood: nil,
                        customMoodName: nil,
                        customColorHex: nil,
                        customShape: nil,
                        note: entry.note,
                        tags: entry.tags,
                        photoFileName: entry.photoFileName,
                        audioFileName: entry.audioFileName,
                        audioDuration: entry.audioDuration
                    )
                }
            }
        }

        func deleteRemoteEntry(id: UUID) async -> Bool {
            let ok = lock.withLock { isOnline && deleteSucceeds }
            guard ok else { return false }
            lock.withLock {
                remoteEntries.removeValue(forKey: id)
                deletedIDsLog.append(id)
            }
            return true
        }

        func syncProfile() async {}
    }

    private func makeIsolatedSuites() -> (UserDefaults, UserDefaults, String, String) {
        let sharedName = "test.cloudsync.shared.\(UUID().uuidString)"
        let standardName = "test.cloudsync.standard.\(UUID().uuidString)"
        return (UserDefaults(suiteName: sharedName)!, UserDefaults(suiteName: standardName)!, sharedName, standardName)
    }

    func testV2CustomFieldsPreservedWhenRemoteStripsThem() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()
        mock.stripV2FieldsOnPull = true

        let manager = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        manager.addEntry(
            mood: .happy,
            customEmoji: "🥰",
            spectrumMood: SpectrumMoodCategory.amazing.rawValue,
            customMoodName: "Loved",
            customColorHex: "F2A6B3",
            customShape: "heart",
            note: "Warm evening",
            tags: [.coffee]
        )

        await manager.performSyncNow()

        XCTAssertEqual(manager.entries.count, 1)
        let entry = manager.entries[0]
        XCTAssertEqual(entry.spectrumMood, SpectrumMoodCategory.amazing.rawValue)
        XCTAssertEqual(entry.customMoodName, "Loved")
        XCTAssertEqual(entry.customColorHex, "F2A6B3")
        XCTAssertEqual(entry.customShape, "heart")
        XCTAssertEqual(entry.customEmoji, "🥰")
    }

    func testOfflineDeletePersistsAcrossRestartAndNeverResurrects() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()

        let manager1 = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        manager1.addEntry(mood: .happy, note: "To delete offline")
        await manager1.performSyncNow()
        XCTAssertEqual(mock.remoteEntries.count, 1)

        // Go offline and delete entry
        mock.isOnline = false
        let target = manager1.entries[0]
        manager1.deleteEntry(target)
        await manager1.performSyncNow()
        XCTAssertTrue(manager1.entries.isEmpty)
        XCTAssertEqual(mock.remoteEntries.count, 1, "Remote still has entry while offline")

        // Simulate app restart while coming back online
        mock.isOnline = true
        let manager2 = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        XCTAssertTrue(manager2.entries.isEmpty, "Tombstone filters deleted entry on restart")

        await manager2.performSyncNow()
        XCTAssertTrue(manager2.entries.isEmpty, "Deleted entry never resurrects after sync")
        XCTAssertTrue(mock.remoteEntries.isEmpty, "Remote entry deleted once back online")
        XCTAssertTrue(mock.deletedIDsLog.contains(target.id))
    }

    func testOfflineDeleteAllPreservesNewEntryLoggedAfterDeleteAll() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()

        let oldA = MoodEntry(date: Date().addingTimeInterval(-3600), mood: .sad, note: "Old A")
        let oldB = MoodEntry(date: Date().addingTimeInterval(-1800), mood: .angry, note: "Old B")
        mock.remoteEntries[oldA.id] = oldA
        mock.remoteEntries[oldB.id] = oldB

        let manager = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        await manager.performSyncNow()
        XCTAssertEqual(manager.entries.count, 2)

        // Go offline, Delete All Data, then log a brand-new entry offline
        mock.isOnline = false
        let deleteMoment = Date()
        manager.deleteAllEntries(now: deleteMoment)
        XCTAssertTrue(manager.entries.isEmpty)

        manager.addEntry(mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, note: "Fresh post-delete entry")
        XCTAssertEqual(manager.entries.count, 1)

        // Come back online and sync
        mock.isOnline = true
        await manager.performSyncNow()

        XCTAssertEqual(manager.entries.count, 1)
        XCTAssertEqual(manager.entries[0].note, "Fresh post-delete entry")
        XCTAssertNil(mock.remoteEntries[oldA.id])
        XCTAssertNil(mock.remoteEntries[oldB.id])
        XCTAssertEqual(mock.remoteEntries.count, 1)
    }

    func testOfflineEditNotOverwrittenWhenPushFails() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()

        let manager = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        manager.addEntry(mood: .neutral, note: "Original note")
        await manager.performSyncNow()

        // Edit locally while push fails (e.g. server push error, pull succeeds with stale data)
        mock.pushSucceeds = false
        let entry = manager.entries[0]
        manager.updateEntry(entry, mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, note: "Updated offline note", tags: [.exercise])
        await manager.performSyncNow()

        XCTAssertEqual(manager.entries[0].note, "Updated offline note", "Local edit must not be overwritten when push fails")

        // Push recovers -> remote receives updated note
        mock.pushSucceeds = true
        await manager.performSyncNow()
        XCTAssertEqual(mock.remoteEntries[entry.id]?.note, "Updated offline note")
    }

    func testConcurrentSaveEditDeleteDuringActiveSyncDoesNotRaceOrResurrect() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()
        let seedEntry = MoodEntry(date: Date().addingTimeInterval(-600), mood: .neutral, spectrumMood: SpectrumMoodCategory.calm.rawValue, note: "Initial synced")
        mock.remoteEntries[seedEntry.id] = seedEntry

        let manager = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        await manager.performSyncNow()
        XCTAssertEqual(manager.entries.count, 1)

        mock.pullDelayNs = 80_000_000 // 80ms simulated pull latency
        var didMutateDuringPull = false
        mock.onPullStarted = {
            guard !didMutateDuringPull else { return }
            didMutateDuringPull = true
            Task { @MainActor in
                manager.deleteEntry(seedEntry)
                manager.addEntry(mood: .happy, note: "Created during sync")
                if let added = manager.entries.first(where: { $0.note == "Created during sync" }) {
                    manager.updateEntry(added, mood: .happy, note: "Edited during sync", tags: [.outdoors])
                }
                manager.syncWithCloud()
            }
        }

        await manager.performSyncNow()

        XCTAssertFalse(manager.entries.contains(where: { $0.id == seedEntry.id }), "Entry deleted mid-sync must stay deleted")
        XCTAssertEqual(manager.entries.count, 1)
        XCTAssertEqual(manager.entries[0].note, "Edited during sync")
        XCTAssertNil(mock.remoteEntries[seedEntry.id])
        XCTAssertEqual(mock.remoteEntries[manager.entries[0].id]?.note, "Edited during sync")
    }

    func testRepeatedSyncDeduplicatesAndPreservesV1Entries() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()
        let v1 = MoodEntry(date: Date().addingTimeInterval(-500), mood: .sleepy, note: "V1 sleepy")
        mock.remoteEntries[v1.id] = v1

        let manager = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        await manager.performSyncNow()
        await manager.performSyncNow()
        await manager.performSyncNow()

        XCTAssertEqual(manager.entries.count, 1)
        XCTAssertEqual(manager.entries[0].id, v1.id)
        XCTAssertEqual(manager.entries[0].resolvedMood.spectrumCategory, .tired)
    }

    func testOfflineDeleteAllPurgesRemoteOnlyEntriesWithoutReimportingThem() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()
        let remoteOnlyOld = MoodEntry(date: Date().addingTimeInterval(-3600), mood: .sad, note: "Remote only before wipe")
        mock.remoteEntries[remoteOnlyOld.id] = remoteOnlyOld

        let manager = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        XCTAssertTrue(manager.entries.isEmpty)

        // Wipe while offline, then log a new entry offline
        mock.isOnline = false
        manager.deleteAllEntries(now: Date())
        manager.addEntry(mood: .happy, spectrumMood: SpectrumMoodCategory.happy.rawValue, note: "New after wipe")

        // Come back online and sync: remoteOnlyOld must be deleted and NEVER re-imported
        mock.isOnline = true
        await manager.performSyncNow()

        XCTAssertNil(mock.remoteEntries[remoteOnlyOld.id])
        XCTAssertEqual(manager.entries.count, 1)
        XCTAssertEqual(manager.entries[0].note, "New after wipe")
    }

    func testV2EditClearingCustomFieldsPropagatesFromRemote() async {
        let (shared, standard, sharedName, standardName) = makeIsolatedSuites()
        defer {
            shared.removePersistentDomain(forName: sharedName)
            standard.removePersistentDomain(forName: standardName)
        }
        let mock = MockCloudSyncClient()
        let entryID = UUID()
        let customEntry = MoodEntry(
            id: entryID,
            date: Date().addingTimeInterval(-300),
            mood: .happy,
            customEmoji: "🥰",
            spectrumMood: SpectrumMoodCategory.amazing.rawValue,
            customMoodName: "Loved",
            customColorHex: "F2A6B3",
            customShape: "heart",
            note: "Initial custom"
        )
        let manager = DataManager(sharedDefaults: shared, standardDefaults: standard, enableCloudSync: false, cloudClient: mock)
        manager.addEntryIfMissing(customEntry)
        await manager.performSyncNow()

        // Simulate another V2 device editing the entry to a standard V2 mood (clearing custom fields)
        mock.remoteEntries[entryID] = MoodEntry(
            id: entryID,
            date: customEntry.date,
            mood: .happy,
            customEmoji: nil,
            spectrumMood: SpectrumMoodCategory.happy.rawValue,
            customMoodName: nil,
            customColorHex: nil,
            customShape: nil,
            note: "Switched to standard"
        )

        await manager.performSyncNow()

        XCTAssertEqual(manager.entries.count, 1)
        let updated = manager.entries[0]
        XCTAssertEqual(updated.spectrumMood, SpectrumMoodCategory.happy.rawValue)
        XCTAssertEqual(updated.note, "Switched to standard")
        XCTAssertNil(updated.customEmoji)
        XCTAssertNil(updated.customMoodName)
        XCTAssertNil(updated.customColorHex)
        XCTAssertNil(updated.customShape)
    }
}

// MARK: - CloudKit Record Mapping & FutureLetter Cloud Merge Tests
final class CloudKitMappingAndFutureLetterMergeTests: XCTestCase {

    func testCloudKitRecordRoundTripV1AndV2AndMediaAssets() {
        let zoneID = CKRecordZone.ID(zoneName: "MoodFlexPrivateZone", ownerName: CKCurrentUserDefaultName)

        // 1. V1 Entry round-trip
        let v1Entry = MoodEntry(
            id: UUID(),
            date: Date(timeIntervalSince1970: 1_700_000_000),
            mood: .happy,
            note: "V1 sunny walk",
            tags: [.outdoors, .exercise]
        )
        let v1Record = CloudKitSyncService.makeRecord(from: v1Entry, zoneID: zoneID)
        let decodedV1 = CloudKitSyncService.makeEntry(from: v1Record, persistAssets: false)
        XCTAssertNotNil(decodedV1)
        XCTAssertEqual(decodedV1?.id, v1Entry.id)
        XCTAssertEqual(decodedV1?.mood, .happy)
        XCTAssertEqual(decodedV1?.note, "V1 sunny walk")
        XCTAssertEqual(decodedV1?.tags, [.outdoors, .exercise])
        XCTAssertNil(decodedV1?.spectrumMood)

        // 2. V2 Custom Mood + Media CKAsset round-trip
        let photoFile = "test_ck_photo_\(UUID().uuidString).jpg"
        let audioFile = "test_ck_audio_\(UUID().uuidString).m4a"
        let photoBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02])
        let audioBytes = Data([0x00, 0x00, 0x00, 0x20, 0x66, 0x74, 0x79, 0x70])
        MediaStorage.save(data: photoBytes, fileName: photoFile)
        MediaStorage.save(data: audioBytes, fileName: audioFile)
        defer {
            MediaStorage.delete(fileName: photoFile)
            MediaStorage.delete(fileName: audioFile)
        }

        let v2Entry = MoodEntry(
            id: UUID(),
            date: Date(timeIntervalSince1970: 1_750_000_000),
            mood: .happy,
            customEmoji: "🥰",
            spectrumMood: SpectrumMoodCategory.amazing.rawValue,
            customMoodName: "Loved",
            customColorHex: "F2A6B3",
            customShape: "heart",
            note: "V2 custom memory",
            tags: [.family],
            photoFileName: photoFile,
            audioFileName: audioFile,
            audioDuration: 12.5
        )
        let v2Record = CloudKitSyncService.makeRecord(from: v2Entry, zoneID: zoneID)
        XCTAssertNotNil(v2Record["photoAsset"] as? CKAsset)
        XCTAssertNotNil(v2Record["audioAsset"] as? CKAsset)

        let decodedV2 = CloudKitSyncService.makeEntry(from: v2Record, persistAssets: false)
        XCTAssertNotNil(decodedV2)
        XCTAssertEqual(decodedV2?.customEmoji, "🥰")
        XCTAssertEqual(decodedV2?.spectrumMood, SpectrumMoodCategory.amazing.rawValue)
        XCTAssertEqual(decodedV2?.customMoodName, "Loved")
        XCTAssertEqual(decodedV2?.customColorHex, "F2A6B3")
        XCTAssertEqual(decodedV2?.customShape, "heart")
        XCTAssertEqual(decodedV2?.photoFileName, photoFile)
        XCTAssertEqual(decodedV2?.audioFileName, audioFile)
        XCTAssertEqual(decodedV2?.audioDuration, 12.5)
        XCTAssertEqual(decodedV2?.photoData, photoBytes)
        XCTAssertEqual(decodedV2?.audioData, audioBytes)

        // 3. Cleared custom fields (nil)
        let clearedEntry = MoodEntry(
            id: v2Entry.id,
            date: v2Entry.date,
            mood: .neutral,
            customEmoji: nil,
            spectrumMood: SpectrumMoodCategory.calm.rawValue,
            customMoodName: nil,
            customColorHex: nil,
            customShape: nil,
            note: "Cleared custom"
        )
        let clearedRecord = CloudKitSyncService.makeRecord(from: clearedEntry, zoneID: zoneID)
        XCTAssertNil(clearedRecord["tags"])
        let decodedCleared = CloudKitSyncService.makeEntry(from: clearedRecord, persistAssets: false)
        XCTAssertNil(decodedCleared?.customEmoji)
        XCTAssertNil(decodedCleared?.customMoodName)
        XCTAssertNil(decodedCleared?.customColorHex)
        XCTAssertNil(decodedCleared?.customShape)
        XCTAssertEqual(decodedCleared?.tags, [])
        XCTAssertEqual(decodedCleared?.spectrumMood, SpectrumMoodCategory.calm.rawValue)
    }

    @MainActor
    func testFutureLetterStoreMergeFromCloud() {
        let suite = "test.moodflex.futureletter.cloud.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("fl_merge_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let localURL = tempDir.appendingPathComponent("local_letters.json")
        let remoteURL = tempDir.appendingPathComponent("remote_letters.json")

        let localStore = FutureLetterStore(storageURL: localURL, defaults: defaults)
        localStore.sealNewLetter(body: "Local active letter", milestone: .seven, now: Date(timeIntervalSince1970: 1_700_000_000))

        let remoteStore = FutureLetterStore(storageURL: remoteURL, defaults: defaults)
        remoteStore.sealNewLetter(body: "Remote archived letter", milestone: .seven, now: Date(timeIntervalSince1970: 1_690_000_000))
        remoteStore.openActiveLetter(entries: [], now: Date(timeIntervalSince1970: 1_695_000_000))
        remoteStore.archiveOpenedActiveLetter()
        remoteStore.sealNewLetter(body: "Remote newer active letter", milestone: .twentyOne, now: Date(timeIntervalSince1970: 1_710_000_000))

        guard let remoteData = remoteStore.exportPayloadData() else {
            XCTFail("Expected non-nil remote payload data")
            return
        }

        localStore.mergeFromCloud(payloadData: remoteData)

        XCTAssertEqual(localStore.activeLetter?.body, "Remote newer active letter")
        XCTAssertEqual(localStore.archivedLetters.count, 1)
        XCTAssertEqual(localStore.archivedLetters.first?.body, "Remote archived letter")
    }
}

// MARK: - Full-App 3-Language Regression QA (All Moods, Insights, Patterns, Weekly Story, PDF, Wheel Sound)
final class FullAppQARegressionTests: XCTestCase {

    func testAllMoodsAndAnalyticsAndPDFAndWeeklyStoryAcrossAll3Languages() {
        let originalLang = UserDefaults.standard.string(forKey: AppLanguage.storageKey)
        defer {
            if let originalLang {
                UserDefaults.standard.set(originalLang, forKey: AppLanguage.storageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: AppLanguage.storageKey)
            }
        }

        let calendar = Calendar.current
        let now = Date()

        // Build 14 days of entries covering ALL 8 built-in moods + 2 custom emoji moods
        var entries: [MoodEntry] = []
        let allCategories = SpectrumMoodCategory.allCases
        for dayOffset in 0..<14 {
            guard let dayDate = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let category = allCategories[dayOffset % allCategories.count]
            let tag = MoodTag.allCases[dayOffset % MoodTag.allCases.count]
            entries.append(MoodEntry(
                date: dayDate,
                mood: .happy,
                customEmoji: category.emoji,
                spectrumMood: category.rawValue,
                note: "Day \(dayOffset) reflection for \(category.rawValue)",
                tags: [tag, .outdoors]
            ))
        }
        // Add 2 custom emoji entries
        entries.append(MoodEntry(
            date: now,
            mood: .happy,
            customEmoji: "🥰",
            spectrumMood: SpectrumMoodCategory.amazing.rawValue,
            customMoodName: "Loved",
            customColorHex: "F2A6B3",
            customShape: "heart",
            note: "Custom Loved check-in",
            tags: [.family]
        ))
        entries.append(MoodEntry(
            date: calendar.date(byAdding: .day, value: -2, to: now) ?? now,
            mood: .neutral,
            customEmoji: "🤯",
            spectrumMood: SpectrumMoodCategory.anxious.rawValue,
            customMoodName: "Mind Blown",
            customColorHex: "8A7CC8",
            customShape: "anxious_wavy",
            note: "Custom Mind Blown check-in",
            tags: [.work]
        ))

        for lang in [AppLanguage.en, .de, .fa] {
            UserDefaults.standard.set(lang.rawValue, forKey: AppLanguage.storageKey)

            // 1. Verify all 8 moods + 2 custom moods resolve cleanly without "Custom" fallback
            for entry in entries {
                let resolved = entry.resolvedMood
                XCTAssertFalse(resolved.displayName.isEmpty, "Empty displayName in \(lang.rawValue)")
                XCTAssertNotEqual(resolved.displayName, "Custom", "Unexpected Custom label in \(lang.rawValue)")
                XCTAssertFalse(resolved.displayEmoji.isEmpty, "Empty emoji in \(lang.rawValue)")
            }

            // 2. Verify Insights across all 4 date ranges
            for range in AnalyticsDateRange.allCases {
                let dataset = AnalyticsPeriodDataset.build(from: entries, range: range, referenceDate: now)
                let overview = dataset.moodOverview()
                XCTAssertFalse(overview.categories.isEmpty, "Overview empty for \(range.rawValue) in \(lang.rawValue)")
                let pctSum = overview.categories.reduce(0) { $0 + $1.percentage }
                XCTAssertGreaterThanOrEqual(pctSum, 95, "Percentage sum too low in \(lang.rawValue)")
                XCTAssertLessThanOrEqual(pctSum, 105, "Percentage sum too high in \(lang.rawValue)")

                _ = dataset.moodOverTimeBuckets()
                _ = dataset.moodConnections()
                let patterns = dataset.patterns()
                for pattern in patterns {
                    XCTAssertFalse(pattern.headline.contains("%@"), "Leaked %@ in pattern headline (\(lang.rawValue)): \(pattern.headline)")
                    XCTAssertFalse(pattern.headline.contains("%lld"), "Leaked %lld in pattern headline (\(lang.rawValue)): \(pattern.headline)")
                    XCTAssertFalse(pattern.description.contains("%@"), "Leaked %@ in description (\(lang.rawValue)): \(pattern.description)")
                    XCTAssertFalse(pattern.description.contains("%lld"), "Leaked %lld in description (\(lang.rawValue)): \(pattern.description)")
                    XCTAssertFalse(pattern.previewSummary.contains("%@"), "Leaked %@ in previewSummary (\(lang.rawValue)): \(pattern.previewSummary)")
                }
            }

            // 3. Verify Weekly Story Engine
            let story = WeeklyStoryEngine.build(allEntries: entries, referenceDate: now)
            XCTAssertFalse(story.slides.isEmpty, "Weekly story slides empty in \(lang.rawValue)")
            XCTAssertFalse(story.summarySubtitle.contains("%@"), "Leaked %@ in weekly story subtitle (\(lang.rawValue))")
            XCTAssertFalse(story.summarySubtitle.contains("%lld"), "Leaked %lld in weekly story subtitle (\(lang.rawValue))")

            // 4. Verify PDF Report in both Summary & Detailed modes
            for mode in [MoodReportMode.summary, .detailed] {
                let config = MoodReportConfiguration(
                    startDate: calendar.date(byAdding: .day, value: -14, to: now) ?? now,
                    endDate: now,
                    mode: mode,
                    reportLanguage: lang,
                    includeUserName: false,
                    includeNotes: true,
                    includeTags: true,
                    includeSessionNotesSpace: false,
                    userName: "QA"
                )
                let pdfData = MoodReportPDFGenerator.generatePDF(allEntries: entries, config: config)
                XCTAssertGreaterThan(pdfData.count, 1000, "PDF too small for \(lang.rawValue) / \(mode)")
                XCTAssertEqual(String(data: pdfData.prefix(5), encoding: .ascii), "%PDF-")
            }
        }
    }

    func testAllWheelGearSoundStylesGenerateValidWAV() {
        let originalStyle = GearWheelFeedbackEngine.shared.currentStyle
        defer { GearWheelFeedbackEngine.shared.selectSoundStyle(originalStyle) }

        for style in WheelGearSoundStyle.allCases {
            let wav = GearWheelFeedbackEngine.makeMellowClickWAV(style: style)
            XCTAssertGreaterThan(wav.count, 44, "WAV too small for \(style.rawValue)")
            XCTAssertEqual(String(data: wav.prefix(4), encoding: .ascii), "RIFF")
            XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE")
            GearWheelFeedbackEngine.shared.selectSoundStyle(style)
            GearWheelFeedbackEngine.shared.playTick()
        }
    }
}
