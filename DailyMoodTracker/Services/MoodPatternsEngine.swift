import Foundation

/// Centralized, documented thresholds for deterministic local pattern detection.
/// These are descriptive product heuristics, never clinical or causal claims.
struct MoodPatternThresholds: Equatable {
    /// Minimum entries in a time-of-day bucket to compare proportions.
    let minimumTimeSlotEntries: Int
    /// Minimum distinct calendar days in a time-of-day bucket (prevents single-day spikes).
    let minimumTimeSlotDistinctDays: Int
    /// Minimum percentage-point difference between two time slots.
    let minimumTimeSlotProportionDiff: Int

    /// Minimum entries on a specific weekday.
    let minimumWeekdayEntries: Int
    /// Minimum repeated occurrences of that weekday (e.g., at least 2 distinct Mondays).
    let minimumRepeatedWeekdays: Int
    /// Minimum entries on other weekdays for baseline comparison.
    let minimumOtherWeekdaysEntries: Int
    /// Minimum percentage-point difference between target weekday and other weekdays.
    let minimumWeekdayProportionDiff: Int

    /// Minimum entries in current period for period-over-period comparisons.
    let minimumPeriodChangeEntries: Int
    /// Minimum distinct days in current period for period-over-period comparisons.
    let minimumPeriodChangeDistinctDays: Int
    /// Minimum percentage-point shift vs previous period.
    let minimumPeriodChangePercentPointDiff: Int

    /// Minimum entries and distinct days to report emotional variety.
    let minimumVarietyEntries: Int
    let minimumVarietyDistinctDays: Int

    /// Minimum entries and distinct days for complementary tag-mood associations.
    let minimumActivityPatternEntries: Int
    let minimumActivityPatternDistinctDays: Int

    /// Maximum observations shown in Your Patterns.
    let maxObservations: Int

    static let `default` = MoodPatternThresholds(
        minimumTimeSlotEntries: 4,
        minimumTimeSlotDistinctDays: 2,
        minimumTimeSlotProportionDiff: 15,
        minimumWeekdayEntries: 4,
        minimumRepeatedWeekdays: 2,
        minimumOtherWeekdaysEntries: 4,
        minimumWeekdayProportionDiff: 15,
        minimumPeriodChangeEntries: 5,
        minimumPeriodChangeDistinctDays: 3,
        minimumPeriodChangePercentPointDiff: 12,
        minimumVarietyEntries: 5,
        minimumVarietyDistinctDays: 3,
        minimumActivityPatternEntries: 5,
        minimumActivityPatternDistinctDays: 3,
        maxObservations: 3
    )
}

enum PatternTimeOfDay: String, CaseIterable, Equatable {
    case morning
    case afternoon
    case evening
    case night

    var displayName: String {
        switch self {
        case .morning: return L10n.string("Morning")
        case .afternoon: return L10n.string("Afternoon")
        case .evening: return L10n.string("Evening")
        case .night: return L10n.string("Night")
        }
    }

    var lowercaseName: String {
        displayName.lowercased()
    }

    var boundaryDescription: String {
        switch self {
        case .morning: return "06:00–11:59"
        case .afternoon: return "12:00–17:59"
        case .evening: return "18:00–21:59"
        case .night: return "22:00–05:59"
        }
    }

    var emoji: String {
        switch self {
        case .morning: return "🌅"
        case .afternoon: return "☀️"
        case .evening: return "🌆"
        case .night: return "🌙"
        }
    }

    /// Explicit local-timezone hour boundaries:
    /// Morning: 06:00–11:59, Afternoon: 12:00–17:59, Evening: 18:00–21:59, Night: 22:00–05:59.
    static func from(date: Date, calendar: Calendar) -> PatternTimeOfDay {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 6..<12: return .morning
        case 12..<18: return .afternoon
        case 18..<22: return .evening
        default: return .night
        }
    }
}

enum MoodPatternType: String, Equatable {
    case timeOfDay
    case dayOfWeek
    case periodChange
    case emotionalVariety
    case activityAssociation

    var label: String {
        switch self {
        case .timeOfDay: return L10n.string("Time of Day")
        case .dayOfWeek: return L10n.string("Day of Week")
        case .periodChange: return L10n.string("Compared with Previous Period")
        case .emotionalVariety: return L10n.string("Emotional Variety")
        case .activityAssociation: return L10n.string("Tag Pattern")
        }
    }

    var iconName: String {
        switch self {
        case .timeOfDay: return "clock"
        case .dayOfWeek: return "calendar"
        case .periodChange: return "arrow.left.arrow.right"
        case .emotionalVariety: return "circle.grid.2x2"
        case .activityAssociation: return "tag"
        }
    }
}

struct MoodPatternMetricRow: Identifiable, Equatable {
    let label: String
    let value: String
    let category: SpectrumMoodCategory?

    var id: String { label + value }
}

enum MoodPatternSignalPayload {
    case periodChange(
        category: SpectrumMoodCategory,
        currentCount: Int,
        currentTotal: Int,
        currentPct: Int,
        previousCount: Int,
        previousTotal: Int,
        previousPct: Int,
        isIncrease: Bool,
        distinctDays: Int
    )
    case timeOfDay(
        category: SpectrumMoodCategory,
        highSlot: PatternTimeOfDay,
        lowSlot: PatternTimeOfDay,
        highCount: Int,
        highTotal: Int,
        highPct: Int,
        lowCount: Int,
        lowTotal: Int,
        lowPct: Int,
        distinctDays: Int
    )
    case dayOfWeek(
        category: SpectrumMoodCategory,
        weekday: Int,
        weekdayName: String,
        targetCount: Int,
        targetTotal: Int,
        targetPct: Int,
        otherCount: Int,
        otherTotal: Int,
        otherPct: Int,
        repeatedDays: Int
    )
    case emotionalVariety(
        categories: [SpectrumMoodCategory],
        categoryCounts: [(category: SpectrumMoodCategory, count: Int)],
        totalEntries: Int,
        distinctDays: Int,
        range: AnalyticsDateRange
    )
    case activityAssociation(
        tag: MoodTag,
        category: SpectrumMoodCategory,
        count: Int,
        total: Int,
        pct: Int,
        distinctDays: Int
    )
}

struct MoodPatternSignal {
    let id: String
    let type: MoodPatternType
    let payload: MoodPatternSignalPayload
    let accentCategory: SpectrumMoodCategory?
    let iconEmoji: String?
    let supportingEntries: [MoodEntry]
    let distinctDaysCount: Int
    let dateRangeStart: Date?
    let dateRangeEnd: Date?
    let priorityScore: Double
}

struct MoodPatternObservation: Identifiable {
    let id: String
    let type: MoodPatternType
    let headline: String
    let previewSummary: String
    let description: String
    let reflection: String
    let accentCategory: SpectrumMoodCategory?
    let iconEmoji: String?
    let supportingEntries: [MoodEntry]
    let distinctDaysCount: Int
    let metrics: [MoodPatternMetricRow]
    let dateRangeText: String?
    let priorityScore: Double

    var title: String { headline }
    var message: String { description }
}

enum MoodPatternsEngine {
    static func analyze(
        currentEntries: [MoodEntry],
        previousEntries: [MoodEntry],
        range: AnalyticsDateRange,
        calendar: Calendar = .current,
        excludedTags: Set<MoodTag> = [],
        thresholds: MoodPatternThresholds = .default
    ) -> [MoodPatternObservation] {
        guard !currentEntries.isEmpty else { return [] }

        var candidates: [MoodPatternSignal] = []

        if let timeSignal = detectTimeOfDaySignal(
            entries: currentEntries,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(timeSignal)
        }

        if let weekdaySignal = detectDayOfWeekSignal(
            entries: currentEntries,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(weekdaySignal)
        }

        if let periodSignal = detectPeriodChangeSignal(
            currentEntries: currentEntries,
            previousEntries: previousEntries,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(periodSignal)
        }

        if let varietySignal = detectEmotionalVarietySignal(
            entries: currentEntries,
            range: range,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(varietySignal)
        }

        if let activitySignal = detectActivityAssociationSignal(
            entries: currentEntries,
            calendar: calendar,
            excludedTags: excludedTags,
            thresholds: thresholds
        ) {
            candidates.append(activitySignal)
        }

        let sorted = candidates.sorted { lhs, rhs in
            if lhs.priorityScore != rhs.priorityScore {
                return lhs.priorityScore > rhs.priorityScore
            }
            if lhs.distinctDaysCount != rhs.distinctDaysCount {
                return lhs.distinctDaysCount > rhs.distinctDaysCount
            }
            return lhs.id < rhs.id
        }

        let topSignals = Array(sorted.prefix(thresholds.maxObservations))
        return PatternCopywriter.composeBatch(signals: topSignals)
    }

    // MARK: - Helpers

    /// Picks the most frequently logged displayEmoji from matching entries (preserving custom emojis),
    /// falling back to the category's default emoji.
    private static func representativeEmoji(
        from matchingEntries: [MoodEntry],
        fallbackCategory: SpectrumMoodCategory
    ) -> String {
        guard !matchingEntries.isEmpty else { return fallbackCategory.emoji }
        let sortedNewestFirst = matchingEntries.sorted { $0.date > $1.date }
        var counts: [String: Int] = [:]
        var latestDate: [String: Date] = [:]
        for entry in sortedNewestFirst {
            let emoji = entry.displayEmoji
            counts[emoji, default: 0] += 1
            if latestDate[emoji] == nil {
                latestDate[emoji] = entry.date
            }
        }
        let best = counts.max { lhs, rhs in
            if lhs.value != rhs.value {
                return lhs.value < rhs.value
            }
            return (latestDate[lhs.key] ?? .distantPast) < (latestDate[rhs.key] ?? .distantPast)
        }
        return best?.key ?? fallbackCategory.emoji
    }

    private static func dateBounds(for entries: [MoodEntry]) -> (start: Date?, end: Date?) {
        guard let minDate = entries.map(\.date).min(),
              let maxDate = entries.map(\.date).max() else {
            return (nil, nil)
        }
        return (minDate, maxDate)
    }

    // MARK: - 1. Time of Day (Proportion-based across all 8 Spectrum categories)
    private static func detectTimeOfDaySignal(
        entries: [MoodEntry],
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternSignal? {
        let grouped = Dictionary(grouping: entries) { PatternTimeOfDay.from(date: $0.date, calendar: calendar) }

        let qualifiedSlots = PatternTimeOfDay.allCases.filter { slot in
            guard let slotEntries = grouped[slot],
                  slotEntries.count >= thresholds.minimumTimeSlotEntries else { return false }
            let days = Set(slotEntries.map { calendar.startOfDay(for: $0.date) }).count
            return days >= thresholds.minimumTimeSlotDistinctDays
        }

        guard qualifiedSlots.count >= 2 else { return nil }

        struct Candidate {
            let category: SpectrumMoodCategory
            let highSlot: PatternTimeOfDay
            let lowSlot: PatternTimeOfDay
            let highPct: Int
            let lowPct: Int
            let highCount: Int
            let highTotal: Int
            let lowCount: Int
            let lowTotal: Int
            let diff: Int
            let distinctDays: Int
            let matchingEntries: [MoodEntry]
            let allSlotEntriesCount: Int
        }

        var best: Candidate?

        for category in SpectrumMoodCategory.allCases {
            for highSlot in qualifiedSlots {
                for lowSlot in qualifiedSlots where highSlot != lowSlot {
                    let highList = grouped[highSlot] ?? []
                    let lowList = grouped[lowSlot] ?? []
                    let highMatching = highList.filter { $0.resolvedMood.spectrumCategory == category }
                    let highCount = highMatching.count
                    guard highCount >= 2 else { continue }

                    let highCategoryDistinctDays = Set(highMatching.map { calendar.startOfDay(for: $0.date) }).count
                    guard highCategoryDistinctDays >= 2 else { continue }

                    let lowCount = lowList.filter { $0.resolvedMood.spectrumCategory == category }.count
                    let highPct = Int(round((Double(highCount) / Double(highList.count)) * 100.0))
                    let lowPct = Int(round((Double(lowCount) / Double(lowList.count)) * 100.0))
                    let diff = highPct - lowPct
                    guard diff >= thresholds.minimumTimeSlotProportionDiff else { continue }

                    let cand = Candidate(
                        category: category,
                        highSlot: highSlot,
                        lowSlot: lowSlot,
                        highPct: highPct,
                        lowPct: lowPct,
                        highCount: highCount,
                        highTotal: highList.count,
                        lowCount: lowCount,
                        lowTotal: lowList.count,
                        diff: diff,
                        distinctDays: highCategoryDistinctDays,
                        matchingEntries: highMatching.sorted { $0.date > $1.date },
                        allSlotEntriesCount: highList.count + lowList.count
                    )

                    if let currentBest = best {
                        if cand.diff != currentBest.diff {
                            if cand.diff > currentBest.diff { best = cand }
                        } else if cand.allSlotEntriesCount > currentBest.allSlotEntriesCount {
                            best = cand
                        }
                    } else {
                        best = cand
                    }
                }
            }
        }

        guard let win = best else { return nil }

        let bounds = dateBounds(for: win.matchingEntries)
        let coverageScore = min(20.0, Double(win.allSlotEntriesCount))
        let dayScore = Double(win.distinctDays) * 3.0
        let diffScore = Double(win.diff)

        return MoodPatternSignal(
            id: "time-\(win.category.rawValue)-\(win.highSlot.rawValue)-\(win.lowSlot.rawValue)",
            type: .timeOfDay,
            payload: .timeOfDay(
                category: win.category,
                highSlot: win.highSlot,
                lowSlot: win.lowSlot,
                highCount: win.highCount,
                highTotal: win.highTotal,
                highPct: win.highPct,
                lowCount: win.lowCount,
                lowTotal: win.lowTotal,
                lowPct: win.lowPct,
                distinctDays: win.distinctDays
            ),
            accentCategory: win.category,
            iconEmoji: representativeEmoji(from: win.matchingEntries, fallbackCategory: win.category),
            supportingEntries: win.matchingEntries,
            distinctDaysCount: win.distinctDays,
            dateRangeStart: bounds.start,
            dateRangeEnd: bounds.end,
            priorityScore: diffScore + dayScore + coverageScore
        )
    }

    // MARK: - 2. Day of Week (Requires repeated weekdays & multi-day matching category)
    private static func detectDayOfWeekSignal(
        entries: [MoodEntry],
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternSignal? {
        let grouped = Dictionary(grouping: entries) { calendar.component(.weekday, from: $0.date) }
        var localizedCalendar = calendar
        localizedCalendar.locale = AppLanguage.currentLocale
        let weekdayNames = localizedCalendar.weekdaySymbols

        struct Candidate {
            let weekday: Int
            let weekdayName: String
            let category: SpectrumMoodCategory
            let pct: Int
            let otherPct: Int
            let count: Int
            let total: Int
            let otherCount: Int
            let otherTotal: Int
            let repeatedDays: Int
            let diff: Int
            let matchingEntries: [MoodEntry]
        }

        var best: Candidate?

        for weekday in 1...7 {
            guard let targetEntries = grouped[weekday],
                  targetEntries.count >= thresholds.minimumWeekdayEntries else { continue }

            let repeatedDates = Set(targetEntries.map { calendar.startOfDay(for: $0.date) }).count
            guard repeatedDates >= thresholds.minimumRepeatedWeekdays else { continue }

            let otherEntries = entries.filter { calendar.component(.weekday, from: $0.date) != weekday }
            guard otherEntries.count >= thresholds.minimumOtherWeekdaysEntries else { continue }

            let name = weekdayNames[(weekday - 1) % weekdayNames.count]

            for category in SpectrumMoodCategory.allCases {
                let targetMatching = targetEntries.filter { $0.resolvedMood.spectrumCategory == category }
                let targetCount = targetMatching.count
                guard targetCount >= 2 else { continue }

                let targetCategoryDistinctDays = Set(targetMatching.map { calendar.startOfDay(for: $0.date) }).count
                guard targetCategoryDistinctDays >= 2 else { continue }

                let otherCount = otherEntries.filter { $0.resolvedMood.spectrumCategory == category }.count
                let pct = Int(round((Double(targetCount) / Double(targetEntries.count)) * 100.0))
                let otherPct = Int(round((Double(otherCount) / Double(otherEntries.count)) * 100.0))
                let diff = pct - otherPct
                guard diff >= thresholds.minimumWeekdayProportionDiff else { continue }

                let cand = Candidate(
                    weekday: weekday,
                    weekdayName: name,
                    category: category,
                    pct: pct,
                    otherPct: otherPct,
                    count: targetCount,
                    total: targetEntries.count,
                    otherCount: otherCount,
                    otherTotal: otherEntries.count,
                    repeatedDays: targetCategoryDistinctDays,
                    diff: diff,
                    matchingEntries: targetMatching.sorted { $0.date > $1.date }
                )

                if let currentBest = best {
                    if cand.diff != currentBest.diff {
                        if cand.diff > currentBest.diff { best = cand }
                    } else if cand.repeatedDays > currentBest.repeatedDays {
                        best = cand
                    }
                } else {
                    best = cand
                }
            }
        }

        guard let win = best else { return nil }
        let bounds = dateBounds(for: win.matchingEntries)

        return MoodPatternSignal(
            id: "weekday-\(win.weekday)-\(win.category.rawValue)",
            type: .dayOfWeek,
            payload: .dayOfWeek(
                category: win.category,
                weekday: win.weekday,
                weekdayName: win.weekdayName,
                targetCount: win.count,
                targetTotal: win.total,
                targetPct: win.pct,
                otherCount: win.otherCount,
                otherTotal: win.otherTotal,
                otherPct: win.otherPct,
                repeatedDays: win.repeatedDays
            ),
            accentCategory: win.category,
            iconEmoji: representativeEmoji(from: win.matchingEntries, fallbackCategory: win.category),
            supportingEntries: win.matchingEntries,
            distinctDaysCount: win.repeatedDays,
            dateRangeStart: bounds.start,
            dateRangeEnd: bounds.end,
            priorityScore: Double(win.diff) + Double(win.repeatedDays) * 4.0 + min(15.0, Double(win.total))
        )
    }

    // MARK: - 3. Changes Compared with Previous Period (Sparse-baseline safe)
    private static func detectPeriodChangeSignal(
        currentEntries: [MoodEntry],
        previousEntries: [MoodEntry],
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternSignal? {
        guard currentEntries.count >= thresholds.minimumPeriodChangeEntries,
              previousEntries.count >= max(8, thresholds.minimumPeriodChangeEntries) else {
            return nil
        }

        let currentDays = Set(currentEntries.map { calendar.startOfDay(for: $0.date) }).count
        let previousDays = Set(previousEntries.map { calendar.startOfDay(for: $0.date) }).count
        guard currentDays >= max(3, thresholds.minimumPeriodChangeDistinctDays),
              previousDays >= 3 else {
            return nil
        }

        struct Candidate {
            let category: SpectrumMoodCategory
            let currentPct: Int
            let previousPct: Int
            let currentCount: Int
            let previousCount: Int
            let absDiff: Int
            let isIncrease: Bool
            let matchingEntries: [MoodEntry]
        }

        var best: Candidate?

        for category in SpectrumMoodCategory.allCases {
            let curMatching = currentEntries.filter { $0.resolvedMood.spectrumCategory == category }
            let prevMatching = previousEntries.filter { $0.resolvedMood.spectrumCategory == category }
            let curCount = curMatching.count
            let prevCount = prevMatching.count

            guard max(curCount, prevCount) >= 3 else { continue }
            if prevCount == 0 && (previousEntries.count < 10 || previousDays < 4) {
                continue
            }

            let curPct = Int(round((Double(curCount) / Double(currentEntries.count)) * 100.0))
            let prevPct = Int(round((Double(prevCount) / Double(previousEntries.count)) * 100.0))
            let absDiff = abs(curPct - prevPct)
            guard absDiff >= thresholds.minimumPeriodChangePercentPointDiff else { continue }

            let supporting = (curCount > 0 ? curMatching : prevMatching).sorted { $0.date > $1.date }

            let cand = Candidate(
                category: category,
                currentPct: curPct,
                previousPct: prevPct,
                currentCount: curCount,
                previousCount: prevCount,
                absDiff: absDiff,
                isIncrease: curPct > prevPct,
                matchingEntries: supporting
            )

            if let currentBest = best {
                if cand.absDiff > currentBest.absDiff { best = cand }
            } else {
                best = cand
            }
        }

        guard let win = best else { return nil }
        let bounds = dateBounds(for: currentEntries)

        return MoodPatternSignal(
            id: "period-\(win.category.rawValue)-\(win.isIncrease ? "up" : "down")",
            type: .periodChange,
            payload: .periodChange(
                category: win.category,
                currentCount: win.currentCount,
                currentTotal: currentEntries.count,
                currentPct: win.currentPct,
                previousCount: win.previousCount,
                previousTotal: previousEntries.count,
                previousPct: win.previousPct,
                isIncrease: win.isIncrease,
                distinctDays: currentDays
            ),
            accentCategory: win.category,
            iconEmoji: representativeEmoji(from: win.matchingEntries, fallbackCategory: win.category),
            supportingEntries: win.matchingEntries,
            distinctDaysCount: currentDays,
            dateRangeStart: bounds.start,
            dateRangeEnd: bounds.end,
            priorityScore: Double(win.absDiff) + Double(currentDays) * 2.5 + 8.0
        )
    }

    // MARK: - 4. Emotional Variety
    private static func detectEmotionalVarietySignal(
        entries: [MoodEntry],
        range: AnalyticsDateRange,
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternSignal? {
        guard entries.count >= thresholds.minimumVarietyEntries else { return nil }
        let distinctDays = Set(entries.map { calendar.startOfDay(for: $0.date) }).count
        guard distinctDays >= thresholds.minimumVarietyDistinctDays else { return nil }

        let uniqueCategories = Set(entries.map { $0.resolvedMood.spectrumCategory })
        let ordered = SpectrumMoodCategory.allCases.filter { uniqueCategories.contains($0) }
        guard !ordered.isEmpty else { return nil }

        let categoryCounts = ordered.map { cat in
            (category: cat, count: entries.filter { $0.resolvedMood.spectrumCategory == cat }.count)
        }
        let sortedEntries = entries.sorted { $0.date > $1.date }
        let bounds = dateBounds(for: sortedEntries)

        let dominantCategory = categoryCounts.max(by: { $0.count < $1.count })?.category ?? ordered[0]
        let dominantEntries = sortedEntries.filter { $0.resolvedMood.spectrumCategory == dominantCategory }

        return MoodPatternSignal(
            id: "variety-\(range.rawValue)-\(ordered.count)",
            type: .emotionalVariety,
            payload: .emotionalVariety(
                categories: ordered,
                categoryCounts: categoryCounts,
                totalEntries: entries.count,
                distinctDays: distinctDays,
                range: range
            ),
            accentCategory: nil,
            iconEmoji: representativeEmoji(from: dominantEntries, fallbackCategory: dominantCategory),
            supportingEntries: sortedEntries,
            distinctDaysCount: distinctDays,
            dateRangeStart: bounds.start,
            dateRangeEnd: bounds.end,
            priorityScore: 22.0 + Double(ordered.count) * 2.0 + Double(distinctDays) * 1.5
        )
    }

    // MARK: - 5. Repeated Activity & Mood Associations (Non-duplicating Mood Connections)
    private static func detectActivityAssociationSignal(
        entries: [MoodEntry],
        calendar: Calendar,
        excludedTags: Set<MoodTag>,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternSignal? {
        struct Candidate {
            let tag: MoodTag
            let category: SpectrumMoodCategory
            let count: Int
            let total: Int
            let pct: Int
            let distinctDays: Int
            let matchingEntries: [MoodEntry]
        }

        var best: Candidate?

        for tag in MoodTag.allCases where !excludedTags.contains(tag) {
            let matchingTagEntries = entries.filter { $0.tags.contains(tag) }
            guard matchingTagEntries.count >= thresholds.minimumActivityPatternEntries else { continue }

            let tagDistinctDays = Set(matchingTagEntries.map { calendar.startOfDay(for: $0.date) }).count
            guard tagDistinctDays >= thresholds.minimumActivityPatternDistinctDays else { continue }

            for category in SpectrumMoodCategory.allCases {
                let catMatching = matchingTagEntries.filter { $0.resolvedMood.spectrumCategory == category }
                let catCount = catMatching.count
                let catDistinctDays = Set(catMatching.map { calendar.startOfDay(for: $0.date) }).count
                let pct = Int(round((Double(catCount) / Double(matchingTagEntries.count)) * 100.0))
                guard catCount >= 3, catDistinctDays >= 2, pct >= 50 else { continue }

                let cand = Candidate(
                    tag: tag,
                    category: category,
                    count: catCount,
                    total: matchingTagEntries.count,
                    pct: pct,
                    distinctDays: catDistinctDays,
                    matchingEntries: catMatching.sorted { $0.date > $1.date }
                )

                if let currentBest = best {
                    if cand.pct != currentBest.pct {
                        if cand.pct > currentBest.pct { best = cand }
                    } else if cand.distinctDays > currentBest.distinctDays {
                        best = cand
                    }
                } else {
                    best = cand
                }
            }
        }

        guard let win = best else { return nil }
        let bounds = dateBounds(for: win.matchingEntries)

        return MoodPatternSignal(
            id: "activity-\(win.tag.rawValue)-\(win.category.rawValue)",
            type: .activityAssociation,
            payload: .activityAssociation(
                tag: win.tag,
                category: win.category,
                count: win.count,
                total: win.total,
                pct: win.pct,
                distinctDays: win.distinctDays
            ),
            accentCategory: win.category,
            iconEmoji: representativeEmoji(from: win.matchingEntries, fallbackCategory: win.category),
            supportingEntries: win.matchingEntries,
            distinctDaysCount: win.distinctDays,
            dateRangeStart: bounds.start,
            dateRangeEnd: bounds.end,
            priorityScore: Double(win.pct) * 0.4 + Double(win.distinctDays) * 3.0
        )
    }
}
