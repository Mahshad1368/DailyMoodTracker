import Foundation
import Combine

struct ArchivedWeeklyStory: Identifiable, Codable, Equatable {
    static let currentCalculationVersion = 1

    /// Stable weekly report identifier (e.g., "2026-W51").
    let id: String
    let intervalStart: Date
    let intervalEnd: Date
    let formattedInterval: String
    let entryCount: Int
    let distinctDaysCount: Int
    let distinctEmotionsCount: Int
    let dominantCategoryRaw: String?
    let dominantEmoji: String?
    let summarySubtitle: String
    let shareHeadline: String?
    let calculationVersion: Int
    let generatedAt: Date

    init(
        id: String,
        intervalStart: Date,
        intervalEnd: Date,
        formattedInterval: String,
        entryCount: Int,
        distinctDaysCount: Int,
        distinctEmotionsCount: Int,
        dominantCategoryRaw: String?,
        dominantEmoji: String?,
        summarySubtitle: String,
        shareHeadline: String? = nil,
        calculationVersion: Int,
        generatedAt: Date
    ) {
        self.id = id
        self.intervalStart = intervalStart
        self.intervalEnd = intervalEnd
        self.formattedInterval = formattedInterval
        self.entryCount = entryCount
        self.distinctDaysCount = distinctDaysCount
        self.distinctEmotionsCount = distinctEmotionsCount
        self.dominantCategoryRaw = dominantCategoryRaw
        self.dominantEmoji = dominantEmoji
        self.summarySubtitle = summarySubtitle
        self.shareHeadline = shareHeadline
        self.calculationVersion = calculationVersion
        self.generatedAt = generatedAt
    }

    var anchorDate: Date {
        intervalEnd
    }

    var dominantCategory: SpectrumMoodCategory? {
        guard let raw = dominantCategoryRaw else { return nil }
        return SpectrumMoodCategory(rawValue: raw)
    }

    func monthYearKey(calendar: Calendar = AppLanguage.currentCalendar) -> String {
        let comps = calendar.dateComponents([.year, .month], from: intervalEnd)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        return String(format: "%04d-%02d", y, m)
    }

    func monthYearTitle(calendar: Calendar = AppLanguage.currentCalendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = AppLanguage.currentLocale
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return formatter.string(from: intervalEnd)
    }

    func localizedInterval(calendar: Calendar = AppLanguage.currentCalendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = AppLanguage.currentLocale
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "\(formatter.string(from: intervalStart)) – \(formatter.string(from: intervalEnd))"
    }

    func localizedSummarySubtitle() -> String {
        WeeklyStoryEngine.summarySubtitle(
            entryCount: entryCount,
            dominantCategory: dominantCategory,
            formattedInterval: localizedInterval()
        )
    }

    func localizedHeadline() -> String {
        if let shareHeadline, !shareHeadline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return shareHeadline
        }
        if let dom = dominantCategory {
            return dom.displayName
        }
        return L10n.string("Your Weekly Story")
    }
}

enum WeeklyStorySortOrder: String, CaseIterable, Identifiable {
    case newest
    case oldest

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .newest: return L10n.string("Newest")
        case .oldest: return L10n.string("Oldest")
        }
    }
}

struct WeeklyStoryArchiveGroup: Identifiable {
    let id: String
    let title: String
    let stories: [ArchivedWeeklyStory]
}

final class WeeklyStoryArchiveStore: ObservableObject {
    static let shared = WeeklyStoryArchiveStore()

    @Published private(set) var stories: [ArchivedWeeklyStory] = []

    private let storageURL: URL
    private let defaults: UserDefaults

    init(storageURL: URL? = nil, defaults: UserDefaults = .standard) {
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.storageURL = docs.appendingPathComponent("weekly_stories_archive.json")
        }
        self.defaults = defaults
        load()
    }

    /// Archives a generated WeeklyStoryReport if it contains at least one check-in.
    /// Upserts by stable weekIdentifier so duplicate generation attempts never create duplicate entries.
    func recordIfEligible(report: WeeklyStoryReport, now: Date = Date()) {
        guard report.entryCount > 0 else { return }

        if let idx = stories.firstIndex(where: { $0.id == report.weekIdentifier }) {
            let existing = stories[idx]
            let preserved = ArchivedWeeklyStory(
                id: existing.id,
                intervalStart: existing.intervalStart,
                intervalEnd: existing.intervalEnd,
                formattedInterval: existing.formattedInterval,
                entryCount: report.entryCount,
                distinctDaysCount: report.distinctDaysCount,
                distinctEmotionsCount: report.distinctEmotionsCount,
                dominantCategoryRaw: report.dominantCategory?.rawValue,
                dominantEmoji: report.dominantDisplayEmoji ?? report.dominantCategory?.emoji,
                summarySubtitle: report.summarySubtitle,
                shareHeadline: report.shareHeadline,
                calculationVersion: ArchivedWeeklyStory.currentCalculationVersion,
                generatedAt: existing.generatedAt
            )
            stories[idx] = preserved
        } else {
            let created = ArchivedWeeklyStory(
                id: report.weekIdentifier,
                intervalStart: report.intervalStart,
                intervalEnd: report.intervalEnd,
                formattedInterval: report.formattedInterval,
                entryCount: report.entryCount,
                distinctDaysCount: report.distinctDaysCount,
                distinctEmotionsCount: report.distinctEmotionsCount,
                dominantCategoryRaw: report.dominantCategory?.rawValue,
                dominantEmoji: report.dominantDisplayEmoji ?? report.dominantCategory?.emoji,
                summarySubtitle: report.summarySubtitle,
                shareHeadline: report.shareHeadline,
                calculationVersion: ArchivedWeeklyStory.currentCalculationVersion,
                generatedAt: now
            )
            stories.append(created)
        }
        sortAndPersist()
    }

    /// Reconciles archived summaries against current source entries after historical edits or deletions.
    /// - Preserves original reporting intervals without silently shifting them.
    /// - Removes archived reports (and their personal reflections) if all source entries in that interval were deleted.
    /// - Regenerates summaries when entries within the interval were edited or partially deleted.
    func reconcile(
        with allEntries: [MoodEntry],
        userName: String = "",
        calendar: Calendar = AppLanguage.currentCalendar
    ) {
        var updated: [ArchivedWeeklyStory] = []
        var didChange = false

        for existing in stories {
            let matching = allEntries.filter { $0.date >= existing.intervalStart && $0.date <= existing.intervalEnd }
            if matching.isEmpty {
                // Source entries were deleted: remove archived report and any personal reflection for that week
                defaults.removeObject(forKey: reflectionKey(for: existing.id))
                didChange = true
                continue
            }

            let regenerated = WeeklyStoryEngine.build(
                allEntries: allEntries,
                userName: userName,
                referenceDate: existing.anchorDate,
                calendar: calendar
            )

            let refreshed = ArchivedWeeklyStory(
                id: existing.id,
                intervalStart: existing.intervalStart,
                intervalEnd: existing.intervalEnd,
                formattedInterval: existing.formattedInterval,
                entryCount: regenerated.entryCount,
                distinctDaysCount: regenerated.distinctDaysCount,
                distinctEmotionsCount: regenerated.distinctEmotionsCount,
                dominantCategoryRaw: regenerated.dominantCategory?.rawValue,
                dominantEmoji: regenerated.dominantDisplayEmoji ?? regenerated.dominantCategory?.emoji,
                summarySubtitle: regenerated.summarySubtitle,
                shareHeadline: regenerated.shareHeadline,
                calculationVersion: ArchivedWeeklyStory.currentCalculationVersion,
                generatedAt: existing.generatedAt
            )

            if refreshed != existing {
                didChange = true
            }
            updated.append(refreshed)
        }

        if didChange {
            stories = updated
            sortAndPersist()
        }
    }

    /// Backfills eligible past completed weeks (with `entryCount > 0`) into the gallery
    /// without duplicating existing `weekIdentifier`s or shifting existing intervals.
    func backfillCompletedWeeks(
        from allEntries: [MoodEntry],
        referenceDate now: Date = Date(),
        calendar: Calendar = AppLanguage.currentCalendar
    ) {
        let currentComps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        let currentWeekId = "\(currentComps.yearForWeekOfYear ?? 2026)-W\(currentComps.weekOfYear ?? 1)"

        var existingIDs = Set(stories.map(\.id))
        var weekAnchorById: [String: Date] = [:]

        for entry in allEntries where entry.date <= now {
            let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: entry.date)
            let weekId = "\(comps.yearForWeekOfYear ?? 2026)-W\(comps.weekOfYear ?? 1)"
            guard weekId != currentWeekId, !existingIDs.contains(weekId) else { continue }
            guard weekAnchorById[weekId] == nil else { continue }

            if let interval = calendar.dateInterval(of: .weekOfYear, for: entry.date) {
                let endOfWeek = interval.end.addingTimeInterval(-1)
                if endOfWeek < now {
                    weekAnchorById[weekId] = endOfWeek
                }
            }
        }

        guard !weekAnchorById.isEmpty else { return }

        var didAdd = false
        for (_, anchorDate) in weekAnchorById {
            let report = WeeklyStoryEngine.build(
                allEntries: allEntries,
                userName: "",
                referenceDate: anchorDate,
                calendar: calendar
            )
            guard report.entryCount > 0, !existingIDs.contains(report.weekIdentifier) else { continue }

            let archived = ArchivedWeeklyStory(
                id: report.weekIdentifier,
                intervalStart: report.intervalStart,
                intervalEnd: report.intervalEnd,
                formattedInterval: report.formattedInterval,
                entryCount: report.entryCount,
                distinctDaysCount: report.distinctDaysCount,
                distinctEmotionsCount: report.distinctEmotionsCount,
                dominantCategoryRaw: report.dominantCategory?.rawValue,
                dominantEmoji: report.dominantDisplayEmoji ?? report.dominantCategory?.emoji,
                summarySubtitle: report.summarySubtitle,
                shareHeadline: report.shareHeadline,
                calculationVersion: ArchivedWeeklyStory.currentCalculationVersion,
                generatedAt: now
            )
            stories.append(archived)
            existingIDs.insert(report.weekIdentifier)
            didAdd = true
        }

        if didAdd {
            sortAndPersist()
        }
    }

    func availableYears(calendar: Calendar = AppLanguage.currentCalendar) -> [Int] {
        let years = Set(stories.map { calendar.component(.year, from: $0.anchorDate) })
        return years.sorted(by: >)
    }

    func availableMoods() -> [SpectrumMoodCategory] {
        let present = Set(stories.compactMap(\.dominantCategory))
        return SpectrumMoodCategory.allCases.filter { present.contains($0) }
    }

    func groupedStories(
        sortOrder: WeeklyStorySortOrder = .newest,
        reflectionOnly: Bool = false,
        year: Int? = nil,
        mood: SpectrumMoodCategory? = nil,
        calendar: Calendar = AppLanguage.currentCalendar
    ) -> [WeeklyStoryArchiveGroup] {
        let filtered = stories.filter { story in
            if reflectionOnly && !hasReflection(for: story.id) {
                return false
            }
            if let year, calendar.component(.year, from: story.anchorDate) != year {
                return false
            }
            if let mood, story.dominantCategory != mood {
                return false
            }
            return true
        }

        let sorted = filtered.sorted { lhs, rhs in
            switch sortOrder {
            case .newest:
                return lhs.intervalStart > rhs.intervalStart
            case .oldest:
                return lhs.intervalStart < rhs.intervalStart
            }
        }

        var groupOrder: [String] = []
        var titles: [String: String] = [:]
        var buckets: [String: [ArchivedWeeklyStory]] = [:]

        for story in sorted {
            let key = story.monthYearKey(calendar: calendar)
            if buckets[key] == nil {
                groupOrder.append(key)
                titles[key] = story.monthYearTitle(calendar: calendar)
            }
            buckets[key, default: []].append(story)
        }

        return groupOrder.map { key in
            WeeklyStoryArchiveGroup(
                id: key,
                title: titles[key] ?? key,
                stories: buckets[key] ?? []
            )
        }
    }

    func hasReflection(for weekIdentifier: String) -> Bool {
        !reflectionText(for: weekIdentifier).isEmpty
    }

    func reflectionText(for weekIdentifier: String) -> String {
        (defaults.string(forKey: reflectionKey(for: weekIdentifier)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func saveReflection(_ text: String, for weekIdentifier: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: reflectionKey(for: weekIdentifier))
        } else {
            defaults.set(trimmed, forKey: reflectionKey(for: weekIdentifier))
        }
        objectWillChange.send()
    }

    private func reflectionKey(for weekIdentifier: String) -> String {
        "weeklyStoryReflection_\(weekIdentifier)"
    }

    private func sortAndPersist() {
        stories.sort { $0.intervalStart > $1.intervalStart }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(stories)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            print("⚠️ Failed to persist weekly stories archive: \(error)")
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else {
            stories = []
            return
        }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let loaded = try decoder.decode([ArchivedWeeklyStory].self, from: data)
            stories = loaded.sorted { $0.intervalStart > $1.intervalStart }
        } catch {
            print("⚠️ Failed to decode weekly stories archive: \(error)")
            stories = []
        }
    }
}
