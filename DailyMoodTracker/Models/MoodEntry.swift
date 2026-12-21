//
//  MoodEntry.swift
//  DailyMoodTracker
//
//  Represents a single mood entry with date, mood type, optional note, photo, and voice recording
//

import Foundation
import SwiftUI

/// Activity / context tags that can be attached to a mood entry
enum MoodTag: String, Codable, CaseIterable, Identifiable {
    case work = "work"
    case exercise = "exercise"
    case sleep = "sleep"
    case family = "family"
    case friends = "friends"
    case relax = "relax"
    case coffee = "coffee"
    case outdoors = "outdoors"
    case creative = "creative"
    case music = "music"
    case restaurant = "restaurant"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .work: return L10n.string( "Work")
        case .exercise: return L10n.string( "Exercise")
        case .sleep: return L10n.string( "Sleep")
        case .family: return L10n.string( "Family")
        case .friends: return L10n.string( "Friends")
        case .relax: return L10n.string( "Relax")
        case .coffee: return L10n.string( "Coffee")
        case .outdoors: return L10n.string( "Outdoors")
        case .creative: return L10n.string( "Creative")
        case .music: return L10n.string( "Music")
        case .restaurant: return L10n.string( "Restaurant")
        }
    }

    /// Muted Scandinavian palette tint for each influence tag
    var pillColor: Color {
        switch self {
        case .work: return Color(hex: "A99AB5")
        case .exercise: return Color(hex: "82A695")
        case .sleep: return Color(hex: "8EA5BA")
        case .family: return Color(hex: "C78F99")
        case .friends: return Color(hex: "C9AA78")
        case .relax: return Color(hex: "93AA8C")
        case .coffee: return Color(hex: "C59A7E")
        case .outdoors: return Color(hex: "819FA4")
        case .creative: return Color(hex: "B89CA8")
        case .music: return Color(hex: "9A98B5")
        case .restaurant: return Color(hex: "C99A83")
        }
    }

    var icon: String {
        switch self {
        case .work: return "💼"
        case .exercise: return "🏃"
        case .sleep: return "🛏️"
        case .family: return "🏠"
        case .friends: return "👯"
        case .relax: return "🧘"
        case .coffee: return "☕️"
        case .outdoors: return "🌿"
        case .creative: return "🎨"
        case .music: return "🎧"
        case .restaurant: return "🍽️"
        }
    }
}

/// Participation & consistency milestone for Mood Garden
struct PersonalMilestone: Identifiable, Equatable {
    let id: String
    let emoji: String
    let title: String
    let unlocked: Bool
    let detail: String
}

/// V2 eight-category Spectrum mood identifier (decoupled from UI views for persistence & analytics)
enum SpectrumMoodCategory: String, Codable, CaseIterable, Identifiable {
    case amazing = "amazing"
    case happy = "happy"
    case calm = "calm"
    case neutral = "neutral"
    case sad = "sad"
    case anxious = "anxious"
    case angry = "angry"
    case tired = "tired"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .amazing: return L10n.string( "Amazing")
        case .happy: return L10n.string( "Happy")
        case .calm: return L10n.string( "Calm")
        case .neutral: return L10n.string( "Neutral")
        case .sad: return L10n.string( "Sad")
        case .anxious: return L10n.string( "Anxious")
        case .angry: return L10n.string( "Angry")
        case .tired: return L10n.string( "Tired")
        }
    }

    var emoji: String {
        switch self {
        case .amazing: return "🤩"
        case .happy: return "😊"
        case .calm: return "😌"
        case .neutral: return "😐"
        case .sad: return "😔"
        case .anxious: return "😰"
        case .angry: return "😡"
        case .tired: return "😴"
        }
    }

    var v1MoodType: MoodType {
        switch self {
        case .amazing, .happy: return .happy
        case .calm, .tired: return .sleepy
        case .neutral: return .neutral
        case .sad, .anxious: return .sad
        case .angry: return .angry
        }
    }

    /// Muted Scandinavian accent color for each V2 mood category
    var mutedAccentColor: Color {
        switch self {
        case .amazing: return Color(hex: "D9B66F")
        case .happy: return Color(hex: "DC997D")
        case .calm: return Color(hex: "8EAD9C")
        case .neutral: return Color(hex: "B2A5BD")
        case .sad: return Color(hex: "8299B1")
        case .anxious: return Color(hex: "947E9F")
        case .angry: return Color(hex: "BE7265")
        case .tired: return Color(hex: "929EA3")
        }
    }

    static func fromLegacyV1(_ mood: MoodType) -> SpectrumMoodCategory {
        switch mood {
        case .happy: return .happy
        case .neutral: return .neutral
        case .sad: return .sad
        case .angry: return .angry
        case .sleepy: return .tired
        }
    }
}

/// Centralized, immutable mood resolution result for analytics, history, and display
struct ResolvedMood: Equatable {
    let v1Mood: MoodType
    let spectrumCategory: SpectrumMoodCategory
    let displayName: String
    let displayEmoji: String
    let colorHex: String?
    let shapeRaw: String?
    let isLegacyV1: Bool
    let isCustomEmoji: Bool

    var displayColor: Color {
        if let colorHex, !colorHex.isEmpty {
            return Color(hex: colorHex)
        }
        if isLegacyV1 {
            return v1Mood.color
        }
        return spectrumCategory.mutedAccentColor
    }
}

/// Centralized mood resolution engine preserving V1 historical meaning and V2 snapshots
enum MoodResolver {
    private static let builtInMoodNames: Set<String> = [
        "Amazing", "Happy", "Calm", "Neutral", "Sad", "Anxious", "Angry", "Tired", "Sleepy"
    ]

    private static func resolveCustomName(_ snapName: String) -> String {
        if builtInMoodNames.contains(snapName) {
            return L10n.string(String.LocalizationValue(snapName))
        }
        return snapName
    }

    static func resolve(entry: MoodEntry) -> ResolvedMood {
        let hasCustomEmoji = (entry.customEmoji?.isEmpty == false)

        // 1. V2 entry with explicit Spectrum mood identity (known 8-case identifier)
        if let raw = entry.spectrumMood, let category = SpectrumMoodCategory(rawValue: raw) {
            let name: String
            if hasCustomEmoji {
                if let snapName = entry.customMoodName, !snapName.isEmpty {
                    name = resolveCustomName(snapName)
                } else {
                    name = category.displayName
                }
            } else {
                name = category.displayName
            }
            return ResolvedMood(
                v1Mood: entry.mood,
                spectrumCategory: category,
                displayName: name,
                displayEmoji: entry.displayEmoji,
                colorHex: entry.customColorHex,
                shapeRaw: entry.customShape,
                isLegacyV1: false,
                isCustomEmoji: hasCustomEmoji
            )
        }

        // 2. Entry with unknown/future spectrumMood string OR V1 legacy entry (spectrumMood == nil)
        // Never rewrite V1 historical meaning: preserve entry.mood and its V1 name
        let fallbackCategory = SpectrumMoodCategory.fromLegacyV1(entry.mood)
        let name: String
        if hasCustomEmoji, let snapName = entry.customMoodName, !snapName.isEmpty {
            name = resolveCustomName(snapName)
        } else {
            name = entry.mood.name
        }
        return ResolvedMood(
            v1Mood: entry.mood,
            spectrumCategory: fallbackCategory,
            displayName: name,
            displayEmoji: entry.displayEmoji,
            colorHex: entry.customColorHex,
            shapeRaw: entry.customShape,
            isLegacyV1: entry.spectrumMood == nil && !hasCustomEmoji,
            isCustomEmoji: hasCustomEmoji
        )
    }
}

struct MoodEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    let mood: MoodType
    let customEmoji: String?
    let spectrumMood: String?
    let customMoodName: String?
    let customColorHex: String?
    let customShape: String?
    let note: String
    let tags: [MoodTag]
    let photoFileName: String?  // File name in MediaStorage
    let audioFileName: String?  // File name in MediaStorage
    let photoData: Data?        // Legacy inline image data (migrated to file on load)
    let audioData: Data?        // Legacy inline audio data (migrated to file on load)
    let audioDuration: TimeInterval?  // Duration in seconds

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    enum CodingKeys: String, CodingKey {
        case id, date, mood, customEmoji
        case spectrumMood, customMoodName, customColorHex, customShape
        case note, tags
        case photoFileName, audioFileName
        case photoData, audioData, audioDuration
    }

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        mood: MoodType,
        customEmoji: String? = nil,
        spectrumMood: String? = nil,
        customMoodName: String? = nil,
        customColorHex: String? = nil,
        customShape: String? = nil,
        note: String = "",
        tags: [MoodTag] = [],
        photoFileName: String? = nil,
        audioFileName: String? = nil,
        photoData: Data? = nil,
        audioData: Data? = nil,
        audioDuration: TimeInterval? = nil
    ) {
        self.id = id
        self.date = date
        self.mood = mood
        self.customEmoji = customEmoji
        self.spectrumMood = spectrumMood
        self.customMoodName = customMoodName
        self.customColorHex = customColorHex
        self.customShape = customShape
        self.note = note
        self.tags = tags
        self.photoFileName = photoFileName
        self.audioFileName = audioFileName
        self.photoData = photoData
        self.audioData = audioData
        self.audioDuration = audioDuration
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        date = try container.decode(Date.self, forKey: .date)
        mood = try container.decode(MoodType.self, forKey: .mood)
        customEmoji = try container.decodeIfPresent(String.self, forKey: .customEmoji)
        spectrumMood = try container.decodeIfPresent(String.self, forKey: .spectrumMood)
        customMoodName = try container.decodeIfPresent(String.self, forKey: .customMoodName)
        customColorHex = try container.decodeIfPresent(String.self, forKey: .customColorHex)
        customShape = try container.decodeIfPresent(String.self, forKey: .customShape)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        tags = try container.decodeIfPresent([MoodTag].self, forKey: .tags) ?? []
        photoFileName = try container.decodeIfPresent(String.self, forKey: .photoFileName)
        audioFileName = try container.decodeIfPresent(String.self, forKey: .audioFileName)
        photoData = try container.decodeIfPresent(Data.self, forKey: .photoData)
        audioData = try container.decodeIfPresent(Data.self, forKey: .audioData)
        audioDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .audioDuration)
    }

    /// Centralized resolved mood identity (V1 + V2 compatible)
    var resolvedMood: ResolvedMood {
        MoodResolver.resolve(entry: self)
    }

    /// Returns custom emoji if set, otherwise the V2 spectrum category emoji or legacy V1 mood emoji
    var displayEmoji: String {
        if let customEmoji, !customEmoji.isEmpty {
            return customEmoji
        }
        if let raw = spectrumMood, let category = SpectrumMoodCategory(rawValue: raw) {
            return category.emoji
        }
        return mood.emoji
    }

    /// Returns the date formatted as a string (e.g., "Jan 15, 2025")
    var formattedDate: String {
        let f = Self.dateFormatter
        f.locale = AppLanguage.currentLocale
        return f.string(from: date)
    }

    /// Returns the time formatted as a string (e.g., "10:00 AM")
    var formattedTime: String {
        let f = Self.timeFormatter
        f.locale = AppLanguage.currentLocale
        return f.string(from: date)
    }

    /// Returns date and time formatted (e.g., "Jan 15, 10:00 AM")
    var formattedDateTime: String {
        let f = Self.dateTimeFormatter
        f.locale = AppLanguage.currentLocale
        return f.string(from: date)
    }

    /// Returns just the date portion (without time) for comparison
    var dateOnly: Date {
        Calendar.current.startOfDay(for: date)
    }

    /// Resolves photo bytes from file storage first, then legacy inline data
    var resolvedPhotoData: Data? {
        if let photoFileName, let data = MediaStorage.load(fileName: photoFileName) {
            return data
        }
        return photoData
    }

    /// Resolves audio bytes from file storage first, then legacy inline data
    var resolvedAudioData: Data? {
        if let audioFileName, let data = MediaStorage.load(fileName: audioFileName) {
            return data
        }
        return audioData
    }

    var hasPhoto: Bool {
        photoFileName != nil || photoData != nil
    }

    var hasAudio: Bool {
        audioFileName != nil || audioData != nil
    }

    /// Check if entry has attachments
    var hasAttachments: Bool {
        hasPhoto || hasAudio
    }
}
