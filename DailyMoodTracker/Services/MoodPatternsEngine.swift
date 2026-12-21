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

    /// Minimum entries in both current and previous periods (handles zero/sparse baselines).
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
        case .morning: return L10n.string( "Morning")
        case .afternoon: return L10n.string( "Afternoon")
        case .evening: return L10n.string( "Evening")
        case .night: return L10n.string( "Night")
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
        case .timeOfDay: return L10n.string( "Time of Day")
        case .dayOfWeek: return L10n.string( "Day of Week")
        case .periodChange: return L10n.string( "Period Comparison")
        case .emotionalVariety: return L10n.string( "Emotional Variety")
        case .activityAssociation: return L10n.string( "Tag Pattern")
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

struct MoodPatternObservation: Identifiable {
    let id: String
    let type: MoodPatternType
    let title: String
    let message: String
    let accentCategory: SpectrumMoodCategory?
    let iconEmoji: String?
    let supportingEntries: [MoodEntry]
    let distinctDaysCount: Int
    let metrics: [MoodPatternMetricRow]
    let footnote: String?
    let priorityScore: Double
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

        var candidates: [MoodPatternObservation] = []

        if let timePattern = detectTimeOfDayPattern(
            entries: currentEntries,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(timePattern)
        }

        if let weekdayPattern = detectDayOfWeekPattern(
            entries: currentEntries,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(weekdayPattern)
        }

        if let periodPattern = detectPeriodChangePattern(
            currentEntries: currentEntries,
            previousEntries: previousEntries,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(periodPattern)
        }

        if let varietyPattern = detectEmotionalVarietyPattern(
            entries: currentEntries,
            range: range,
            calendar: calendar,
            thresholds: thresholds
        ) {
            candidates.append(varietyPattern)
        }

        if let activityPattern = detectActivityAssociationPattern(
            entries: currentEntries,
            calendar: calendar,
            excludedTags: excludedTags,
            thresholds: thresholds
        ) {
            candidates.append(activityPattern)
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

        return Array(sorted.prefix(thresholds.maxObservations))
    }

    // MARK: - 1. Time of Day (Proportion-based across all 8 Spectrum categories)
    private static func detectTimeOfDayPattern(
        entries: [MoodEntry],
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternObservation? {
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
            let entries: [MoodEntry]
        }

        var best: Candidate?

        for category in SpectrumMoodCategory.allCases {
            for highSlot in qualifiedSlots {
                for lowSlot in qualifiedSlots where highSlot != lowSlot {
                    let highList = grouped[highSlot] ?? []
                    let lowList = grouped[lowSlot] ?? []
                    let highCount = highList.filter { $0.resolvedMood.spectrumCategory == category }.count
                    let lowCount = lowList.filter { $0.resolvedMood.spectrumCategory == category }.count
                    guard highCount > 0 else { continue }

                    let highPct = Int(round((Double(highCount) / Double(highList.count)) * 100.0))
                    let lowPct = Int(round((Double(lowCount) / Double(lowList.count)) * 100.0))
                    let diff = highPct - lowPct
                    guard diff >= thresholds.minimumTimeSlotProportionDiff else { continue }

                    let combined = (highList + lowList).sorted { $0.date > $1.date }
                    let days = Set(combined.map { calendar.startOfDay(for: $0.date) }).count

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
                        distinctDays: days,
                        entries: combined
                    )

                    if let currentBest = best {
                        if cand.diff != currentBest.diff {
                            if cand.diff > currentBest.diff { best = cand }
                        } else if cand.entries.count > currentBest.entries.count {
                            best = cand
                        }
                    } else {
                        best = cand
                    }
                }
            }
        }

        guard let win = best else { return nil }

        let message = L10n.format(
            "%@ appeared in %lld%% of your %@ check-ins, compared with %lld%% in the %@.",
            win.category.displayName,
            win.highPct,
            win.highSlot.lowercaseName,
            win.lowPct,
            win.lowSlot.lowercaseName
        )
        let coverageScore = min(20.0, Double(win.entries.count))
        let dayScore = Double(win.distinctDays) * 3.0
        let diffScore = Double(win.diff)

        return MoodPatternObservation(
            id: "time-\(win.category.rawValue)-\(win.highSlot.rawValue)-\(win.lowSlot.rawValue)",
            type: .timeOfDay,
            title: L10n.format("%@ vs %@", win.highSlot.displayName, win.lowSlot.displayName),
            message: message,
            accentCategory: win.category,
            iconEmoji: win.category.emoji,
            supportingEntries: win.entries,
            distinctDaysCount: win.distinctDays,
            metrics: [
                MoodPatternMetricRow(
                    label: L10n.format("%@ (%@)", win.highSlot.displayName, win.highSlot.boundaryDescription),
                    value: L10n.format("%lld of %lld (%lld%%)", win.highCount, win.highTotal, win.highPct),
                    category: win.category
                ),
                MoodPatternMetricRow(
                    label: L10n.format("%@ (%@)", win.lowSlot.displayName, win.lowSlot.boundaryDescription),
                    value: L10n.format("%lld of %lld (%lld%%)", win.lowCount, win.lowTotal, win.lowPct),
                    category: nil
                )
            ],
            footnote: L10n.string("Based on local time-of-day proportions rather than raw check-in counts."),
            priorityScore: diffScore + dayScore + coverageScore
        )
    }

    // MARK: - 2. Day of Week (Requires repeated weekdays)
    private static func detectDayOfWeekPattern(
        entries: [MoodEntry],
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternObservation? {
        // Calendar weekday: 1 = Sunday ... 7 = Saturday
        let grouped = Dictionary(grouping: entries) { calendar.component(.weekday, from: $0.date) }
        var localizedCalendar = calendar
        localizedCalendar.locale = AppLanguage.currentLocale
        let weekdayNames = localizedCalendar.weekdaySymbols // Sunday-indexed (0...6)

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
            let entries: [MoodEntry]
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
                let targetCount = targetEntries.filter { $0.resolvedMood.spectrumCategory == category }.count
                guard targetCount > 0 else { continue }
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
                    repeatedDays: repeatedDates,
                    diff: diff,
                    entries: targetEntries.sorted { $0.date > $1.date }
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

        let message = L10n.format(
            "%@ appeared in %lld%% of your %@ check-ins, compared with %lld%% on other days.",
            win.category.displayName,
            win.pct,
            win.weekdayName,
            win.otherPct
        )

        return MoodPatternObservation(
            id: "weekday-\(win.weekday)-\(win.category.rawValue)",
            type: .dayOfWeek,
            title: L10n.format("%@ Pattern", win.weekdayName),
            message: message,
            accentCategory: win.category,
            iconEmoji: win.category.emoji,
            supportingEntries: win.entries,
            distinctDaysCount: win.repeatedDays,
            metrics: [
                MoodPatternMetricRow(
                    label: L10n.format("%@ (%lld days)", win.weekdayName, win.repeatedDays),
                    value: L10n.format("%lld of %lld (%lld%%)", win.count, win.total, win.pct),
                    category: win.category
                ),
                MoodPatternMetricRow(
                    label: L10n.string("Other days"),
                    value: L10n.format("%lld of %lld (%lld%%)", win.otherCount, win.otherTotal, win.otherPct),
                    category: nil
                )
            ],
            footnote: L10n.format("Only reported after repeated %@ check-ins across multiple weeks.", win.weekdayName),
            priorityScore: Double(win.diff) + Double(win.repeatedDays) * 4.0 + min(15.0, Double(win.total))
        )
    }

    // MARK: - 3. Changes Compared with Previous Period (Zero-baseline safe)
    private static func detectPeriodChangePattern(
        currentEntries: [MoodEntry],
        previousEntries: [MoodEntry],
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternObservation? {
        // Suppress if either period lacks a meaningful baseline
        guard currentEntries.count >= thresholds.minimumPeriodChangeEntries,
              previousEntries.count >= thresholds.minimumPeriodChangeEntries else {
            return nil
        }

        let currentDays = Set(currentEntries.map { calendar.startOfDay(for: $0.date) }).count
        guard currentDays >= thresholds.minimumPeriodChangeDistinctDays else { return nil }

        struct Candidate {
            let category: SpectrumMoodCategory
            let currentPct: Int
            let previousPct: Int
            let currentCount: Int
            let previousCount: Int
            let absDiff: Int
            let isIncrease: Bool
        }

        var best: Candidate?

        for category in SpectrumMoodCategory.allCases {
            let curCount = currentEntries.filter { $0.resolvedMood.spectrumCategory == category }.count
            let prevCount = previousEntries.filter { $0.resolvedMood.spectrumCategory == category }.count
            // Require non-zero appearance in at least one and avoid misleading zero-to-tiny jumps
            guard curCount > 0 || prevCount > 0 else { continue }

            let curPct = Int(round((Double(curCount) / Double(currentEntries.count)) * 100.0))
            let prevPct = Int(round((Double(prevCount) / Double(previousEntries.count)) * 100.0))
            let absDiff = abs(curPct - prevPct)
            guard absDiff >= thresholds.minimumPeriodChangePercentPointDiff else { continue }

            let cand = Candidate(
                category: category,
                currentPct: curPct,
                previousPct: prevPct,
                currentCount: curCount,
                previousCount: prevCount,
                absDiff: absDiff,
                isIncrease: curPct > prevPct
            )

            if let currentBest = best {
                if cand.absDiff > currentBest.absDiff { best = cand }
            } else {
                best = cand
            }
        }

        guard let win = best else { return nil }

        let message: String
        if win.isIncrease {
            message = L10n.format(
                "%@ appeared more frequently in your check-ins than during the previous period (%lld%% vs %lld%%).",
                win.category.displayName,
                win.currentPct,
                win.previousPct
            )
        } else {
            message = L10n.format(
                "%@ appeared less frequently in your check-ins than during the previous period (%lld%% vs %lld%%).",
                win.category.displayName,
                win.currentPct,
                win.previousPct
            )
        }

        return MoodPatternObservation(
            id: "period-\(win.category.rawValue)",
            type: .periodChange,
            title: L10n.string("Compared with Previous Period"),
            message: message,
            accentCategory: win.category,
            iconEmoji: win.category.emoji,
            supportingEntries: currentEntries.sorted { $0.date > $1.date },
            distinctDaysCount: currentDays,
            metrics: [
                MoodPatternMetricRow(
                    label: L10n.string("Current period"),
                    value: L10n.format("%lld of %lld (%lld%%)", win.currentCount, currentEntries.count, win.currentPct),
                    category: win.category
                ),
                MoodPatternMetricRow(
                    label: L10n.string("Previous period"),
                    value: L10n.format("%lld of %lld (%lld%%)", win.previousCount, previousEntries.count, win.previousPct),
                    category: nil
                )
            ],
            footnote: L10n.string("Compares equivalent calendar intervals using percentage-point differences."),
            priorityScore: Double(win.absDiff) + Double(currentDays) * 2.5 + 8.0
        )
    }

    // MARK: - 4. Emotional Variety
    private static func detectEmotionalVarietyPattern(
        entries: [MoodEntry],
        range: AnalyticsDateRange,
        calendar: Calendar,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternObservation? {
        guard entries.count >= thresholds.minimumVarietyEntries else { return nil }
        let distinctDays = Set(entries.map { calendar.startOfDay(for: $0.date) }).count
        guard distinctDays >= thresholds.minimumVarietyDistinctDays else { return nil }

        let uniqueCategories = Set(entries.map { $0.resolvedMood.spectrumCategory })
        let ordered = SpectrumMoodCategory.allCases.filter { uniqueCategories.contains($0) }
        guard !ordered.isEmpty else { return nil }

        let message: String
        if range == .sevenDays {
            message = ordered.count == 1
                ? L10n.format("You logged %lld emotion this week.", ordered.count)
                : L10n.format("You logged %lld different emotions this week.", ordered.count)
        } else {
            message = ordered.count == 1
                ? L10n.format("You logged %lld emotion in this period.", ordered.count)
                : L10n.format("You logged %lld different emotions in this period.", ordered.count)
        }

        let metrics = ordered.map { cat in
            let count = entries.filter { $0.resolvedMood.spectrumCategory == cat }.count
            return MoodPatternMetricRow(
                label: cat.displayName,
                value: count == 1 ? L10n.string("1 check-in") : L10n.format("%lld check-ins", count),
                category: cat
            )
        }

        return MoodPatternObservation(
            id: "variety-\(range.rawValue)-\(ordered.count)",
            type: .emotionalVariety,
            title: L10n.string("Emotional Variety"),
            message: message,
            accentCategory: nil,
            iconEmoji: ordered.first?.emoji,
            supportingEntries: entries.sorted { $0.date > $1.date },
            distinctDaysCount: distinctDays,
            metrics: metrics,
            footnote: nil,
            priorityScore: 22.0 + Double(ordered.count) * 2.0 + Double(distinctDays) * 1.5
        )
    }

    // MARK: - 5. Repeated Activity & Mood Associations (Non-duplicating Mood Connections)
    private static func detectActivityAssociationPattern(
        entries: [MoodEntry],
        calendar: Calendar,
        excludedTags: Set<MoodTag>,
        thresholds: MoodPatternThresholds
    ) -> MoodPatternObservation? {
        struct Candidate {
            let tag: MoodTag
            let category: SpectrumMoodCategory
            let count: Int
            let total: Int
            let pct: Int
            let distinctDays: Int
            let entries: [MoodEntry]
        }

        var best: Candidate?

        for tag in MoodTag.allCases where !excludedTags.contains(tag) {
            let matching = entries.filter { $0.tags.contains(tag) }
            guard matching.count >= thresholds.minimumActivityPatternEntries else { continue }

            let distinctDays = Set(matching.map { calendar.startOfDay(for: $0.date) }).count
            guard distinctDays >= thresholds.minimumActivityPatternDistinctDays else { continue }

            for category in SpectrumMoodCategory.allCases {
                let catCount = matching.filter { $0.resolvedMood.spectrumCategory == category }.count
                let pct = Int(round((Double(catCount) / Double(matching.count)) * 100.0))
                guard catCount >= 3, pct >= 50 else { continue }

                let cand = Candidate(
                    tag: tag,
                    category: category,
                    count: catCount,
                    total: matching.count,
                    pct: pct,
                    distinctDays: distinctDays,
                    entries: matching.sorted { $0.date > $1.date }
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

        let message = L10n.format(
            "%@ was logged with %@ in %lld of %lld check-ins across %lld days.",
            win.tag.name,
            win.category.displayName,
            win.count,
            win.total,
            win.distinctDays
        )

        return MoodPatternObservation(
            id: "activity-\(win.tag.rawValue)-\(win.category.rawValue)",
            type: .activityAssociation,
            title: L10n.format("%@ & %@", win.tag.name, win.category.displayName),
            message: message,
            accentCategory: win.category,
            iconEmoji: win.category.emoji,
            supportingEntries: win.entries,
            distinctDaysCount: win.distinctDays,
            metrics: [
                MoodPatternMetricRow(
                    label: L10n.format("%@ check-ins", win.tag.name),
                    value: L10n.format("%lld of %lld (%lld%%)", win.count, win.total, win.pct),
                    category: win.category
                )
            ],
            footnote: L10n.string("Complementary tag pattern not shown in your top Mood Connections."),
            priorityScore: Double(win.pct) * 0.4 + Double(win.distinctDays) * 3.0
        )
    }
}
