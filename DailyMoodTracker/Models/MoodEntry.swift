//
//  MoodEntry.swift
//  DailyMoodTracker
//
//  Represents a single mood entry with date, mood type, optional note, photo, and voice recording
//

import Foundation
import SwiftUI

extension MoodType {
    /// Numeric positivity score (1-5) for trend and correlation calculations
    var positivityScore: Int {
        switch self {
        case .happy: return 5
        case .neutral: return 3
        case .sleepy: return 3
        case .sad: return 2
        case .angry: return 1
        }
    }
}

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

    var id: String { rawValue }

    var name: String {
        switch self {
        case .work: return "Work"
        case .exercise: return "Exercise"
        case .sleep: return "Sleep"
        case .family: return "Family"
        case .friends: return "Friends"
        case .relax: return "Relax"
        case .coffee: return "Coffee"
        case .outdoors: return "Outdoors"
        case .creative: return "Creative"
        case .music: return "Music"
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
        }
    }
}

struct MoodEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    let mood: MoodType
    let customEmoji: String?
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
        case id, date, mood, customEmoji, note, tags
        case photoFileName, audioFileName
        case photoData, audioData, audioDuration
    }

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        mood: MoodType,
        customEmoji: String? = nil,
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
        note = try container.decode(String.self, forKey: .note)
        tags = try container.decodeIfPresent([MoodTag].self, forKey: .tags) ?? []
        photoFileName = try container.decodeIfPresent(String.self, forKey: .photoFileName)
        audioFileName = try container.decodeIfPresent(String.self, forKey: .audioFileName)
        photoData = try container.decodeIfPresent(Data.self, forKey: .photoData)
        audioData = try container.decodeIfPresent(Data.self, forKey: .audioData)
        audioDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .audioDuration)
    }

    /// Returns custom emoji if set, otherwise the base mood emoji
    var displayEmoji: String {
        if let customEmoji, !customEmoji.isEmpty {
            return customEmoji
        }
        return mood.emoji
    }

    /// Returns the date formatted as a string (e.g., "Jan 15, 2025")
    var formattedDate: String {
        Self.dateFormatter.string(from: date)
    }

    /// Returns the time formatted as a string (e.g., "10:00 AM")
    var formattedTime: String {
        Self.timeFormatter.string(from: date)
    }

    /// Returns date and time formatted (e.g., "Jan 15, 10:00 AM")
    var formattedDateTime: String {
        Self.dateTimeFormatter.string(from: date)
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
