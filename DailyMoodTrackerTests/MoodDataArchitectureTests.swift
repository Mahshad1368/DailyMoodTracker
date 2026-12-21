//
//  MoodDataArchitectureTests.swift
//  DailyMoodTrackerTests
//
//  Automated tests for Task 01: Mood Data Architecture & V1 Compatibility
//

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

    // 9. Cloud serialization round trips
    static func testCloudSerializationRoundTrips() {
        let dto = RemoteEntryDTO(
            id: UUID().uuidString,
            date: "2026-12-17T15:00:00.000Z",
            mood: "happy",
            customEmoji: "😍",
            spectrumMood: "happy",
            customMoodName: "In Love",
            customColorHex: "E26D8A",
            customShape: "loved_heart",
            note: "Cloud test",
            tags: ["family"]
        )
        let data = try! JSONEncoder().encode(dto)
        let decoded = try! JSONDecoder().decode(RemoteEntryDTO.self, from: data)
        check(decoded == dto, "RemoteEntryDTO V2 round trip preserves all fields")

        // Legacy remote JSON without V2 fields
        let legacyRemoteJSON = """
        {
          "id": "33333333-3333-3333-3333-333333333333",
          "date": "2025-12-01T10:00:00Z",
          "mood": "neutral",
          "note": "Legacy cloud row",
          "tags": []
        }
        """.data(using: .utf8)!
        let legacyDecoded = try? JSONDecoder().decode(RemoteEntryDTO.self, from: legacyRemoteJSON)
        check(legacyDecoded != nil && legacyDecoded?.spectrumMood == nil, "Legacy RemoteEntryDTO without V2 fields decodes cleanly")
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
}
