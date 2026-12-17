//
//  AnalyticsDateRange.swift
//  DailyMoodTracker
//
//  Centralized Calendar-based date range & analytics dataset calculations.
//

import Foundation

/// Unified analytics time ranges shared across Insights calculations.
enum AnalyticsDateRange: String, CaseIterable, Identifiable {
    case sevenDays = "7D"
    case thirtyDays = "30D"
    case threeMonths = "3M"
    case oneYear = "1Y"

    var id: String { rawValue }

    var shortLabel: String {
        NSLocalizedString(rawValue, comment: "Short analytics date range label")
    }

    var localizedTitle: String {
        switch self {
        case .sevenDays:
            return NSLocalizedString("Last 7 Days", comment: "7D analytics range title")
        case .thirtyDays:
            return NSLocalizedString("Last 30 Days", comment: "30D analytics range title")
        case .threeMonths:
            return NSLocalizedString("Last 3 Months", comment: "3M analytics range title")
        case .oneYear:
            return NSLocalizedString("Last 12 Months", comment: "1Y analytics range title")
        }
    }

    /// Boundary rules:
    /// - `7D`: startOfDay(today - 6 calendar days) ... now (7 calendar days inclusive of today)
    /// - `30D`: startOfDay(today - 29 calendar days) ... now (30 calendar days inclusive of today)
    /// - `3M`: startOfDay(today - 3 calendar months) ... now (rolling 3 calendar months; month-end clamps via Calendar)
    /// - `1Y`: startOfDay(today - 12 calendar months) ... now (rolling 12 calendar months; leap days clamp via Calendar)
    /// - All ranges exclude future entries (`date > now`) and respect local timezone & DST transitions.
    func bounds(referenceDate now: Date = Date(), calendar: Calendar = .current) -> DateRangeBounds {
        let startOfToday = calendar.startOfDay(for: now)

        let start: Date
        let previousStart: Date

        switch self {
        case .sevenDays:
            let s = calendar.date(byAdding: .day, value: -6, to: startOfToday) ?? startOfToday
            start = calendar.startOfDay(for: s)
            let ps = calendar.date(byAdding: .day, value: -7, to: start) ?? start
            previousStart = calendar.startOfDay(for: ps)

        case .thirtyDays:
            let s = calendar.date(byAdding: .day, value: -29, to: startOfToday) ?? startOfToday
            start = calendar.startOfDay(for: s)
            let ps = calendar.date(byAdding: .day, value: -30, to: start) ?? start
            previousStart = calendar.startOfDay(for: ps)

        case .threeMonths:
            let s = calendar.date(byAdding: .month, value: -3, to: startOfToday) ?? startOfToday
            start = calendar.startOfDay(for: s)
            let ps = calendar.date(byAdding: .month, value: -3, to: start) ?? start
            previousStart = calendar.startOfDay(for: ps)

        case .oneYear:
            let s = calendar.date(byAdding: .year, value: -1, to: startOfToday) ?? startOfToday
            start = calendar.startOfDay(for: s)
            let ps = calendar.date(byAdding: .year, value: -1, to: start) ?? start
            previousStart = calendar.startOfDay(for: ps)
        }

        return DateRangeBounds(
            start: start,
            end: now,
            previousStart: previousStart,
            previousEnd: start
        )
    }

    func formattedInterval(referenceDate now: Date = Date(), calendar: Calendar = .current) -> String {
        let b = bounds(referenceDate: now, calendar: calendar)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "\(formatter.string(from: b.start)) – \(formatter.string(from: b.end))"
    }
}

struct DateRangeBounds: Equatable {
    /// Inclusive start of the active period (midnight in user's calendar/timezone)
    let start: Date
    /// Inclusive end of the active period (`now`, excluding future entries)
    let end: Date
    /// Inclusive start of the immediately preceding comparison period
    let previousStart: Date
    /// Exclusive end of the previous comparison period (`== start`)
    let previousEnd: Date

    func containsCurrent(_ date: Date) -> Bool {
        date >= start && date <= end
    }

    func containsPrevious(_ date: Date) -> Bool {
        date >= previousStart && date < previousEnd
    }
}

struct ActivityAssociationStat: Identifiable, Equatable {
    let tag: MoodTag
    let count: Int
    let positivePercent: Double
    var id: MoodTag { tag }
}

/// Single shared dataset for all period-dependent Insights calculations.
struct AnalyticsPeriodDataset {
    let range: AnalyticsDateRange
    let bounds: DateRangeBounds
    let currentEntries: [MoodEntry]
    let previousEntries: [MoodEntry]
    let calendar: Calendar

    static func build(
        from allEntries: [MoodEntry],
        range: AnalyticsDateRange,
        referenceDate now: Date = Date(),
        calendar: Calendar = .current
    ) -> AnalyticsPeriodDataset {
        let bounds = range.bounds(referenceDate: now, calendar: calendar)
        let current = allEntries
            .filter { bounds.containsCurrent($0.date) }
            .sorted { $0.date > $1.date }
        let previous = allEntries
            .filter { bounds.containsPrevious($0.date) }
            .sorted { $0.date > $1.date }

        return AnalyticsPeriodDataset(
            range: range,
            bounds: bounds,
            currentEntries: current,
            previousEntries: previous,
            calendar: calendar
        )
    }

    var entryCount: Int { currentEntries.count }
    var previousEntryCount: Int { previousEntries.count }
    var entryCountDelta: Int { entryCount - previousEntryCount }

    var daysLogged: Int {
        Set(currentEntries.map { calendar.startOfDay(for: $0.date) }).count
    }

    var previousDaysLogged: Int {
        Set(previousEntries.map { calendar.startOfDay(for: $0.date) }).count
    }

    func count(for mood: MoodType) -> Int {
        currentEntries.filter { $0.mood == mood }.count
    }

    func percentage(for mood: MoodType) -> Double {
        guard !currentEntries.isEmpty else { return 0 }
        return Double(count(for: mood)) / Double(currentEntries.count)
    }

    func mostFrequentMood() -> MoodType? {
        guard !currentEntries.isEmpty else { return nil }
        let counts = Dictionary(grouping: currentEntries) { $0.mood }.mapValues(\.count)
        return counts.max(by: { $0.value < $1.value })?.key
    }

    func averagePositivityScore() -> Double? {
        guard !currentEntries.isEmpty else { return nil }
        let total = currentEntries.reduce(0) { $0 + $1.resolvedMood.positivityScore }
        return Double(total) / Double(currentEntries.count)
    }

    func previousAveragePositivityScore() -> Double? {
        guard !previousEntries.isEmpty else { return nil }
        let total = previousEntries.reduce(0) { $0 + $1.resolvedMood.positivityScore }
        return Double(total) / Double(previousEntries.count)
    }

    func activityAssociations() -> [ActivityAssociationStat] {
        var results: [ActivityAssociationStat] = []
        for tag in MoodTag.allCases {
            let matching = currentEntries.filter { $0.tags.contains(tag) }
            guard !matching.isEmpty else { continue }
            let positiveCount = matching.filter { $0.mood == .happy }.count
            let percent = (Double(positiveCount) / Double(matching.count)) * 100.0
            results.append(ActivityAssociationStat(tag: tag, count: matching.count, positivePercent: percent))
        }
        return results.sorted { $0.positivePercent > $1.positivePercent }
    }

    func peakHappinessTimeOfDay() -> Date.TimeOfDay? {
        let happyEntries = currentEntries.filter { $0.mood == .happy }
        guard !happyEntries.isEmpty else { return nil }
        let counts = Dictionary(grouping: happyEntries) { $0.date.timeOfDay }.mapValues(\.count)
        return counts.max(by: { $0.value < $1.value })?.key
    }

    func entries(for category: SpectrumMoodCategory) -> [MoodEntry] {
        currentEntries.filter { $0.resolvedMood.spectrumCategory == category }
    }

    func moodOverview() -> MoodOverviewSummary {
        MoodOverviewSummary.build(from: currentEntries, daysLogged: daysLogged)
    }

    func moodOverTimeBuckets() -> [MoodOverTimeBucket] {
        MoodOverTimeBuilder.build(
            entries: currentEntries,
            range: range,
            bounds: bounds,
            calendar: calendar
        )
    }
}

// MARK: - Mood Over Time (100% Stacked Composition, Zero Arbitrary Scoring)
struct MoodOverTimeSegment: Identifiable, Equatable {
    let category: SpectrumMoodCategory
    let count: Int
    let percentage: Int
    let startPercent: Double
    let endPercent: Double
    var id: String { category.rawValue }
}

struct MoodOverTimeBucket: Identifiable {
    let bucketStart: Date
    let bucketEnd: Date
    let label: String
    let rangeLabel: String
    let entries: [MoodEntry]
    let segments: [MoodOverTimeSegment]

    var id: Date { bucketStart }
    var totalCount: Int { entries.count }
    var isEmpty: Bool { entries.isEmpty }
}

enum MoodOverTimeBuilder {
    static func build(
        entries: [MoodEntry],
        range: AnalyticsDateRange,
        bounds: DateRangeBounds,
        calendar: Calendar
    ) -> [MoodOverTimeBucket] {
        let bucketIntervals = generateIntervals(range: range, bounds: bounds, calendar: calendar)
        let shortDayFmt = DateFormatter()
        shortDayFmt.calendar = calendar
        shortDayFmt.timeZone = calendar.timeZone
        shortDayFmt.dateFormat = range == .sevenDays ? "EEE" : "d"

        let monthFmt = DateFormatter()
        monthFmt.calendar = calendar
        monthFmt.timeZone = calendar.timeZone
        monthFmt.dateFormat = "MMM"

        let fullDateFmt = DateFormatter()
        fullDateFmt.calendar = calendar
        fullDateFmt.timeZone = calendar.timeZone
        fullDateFmt.dateStyle = .medium
        fullDateFmt.timeStyle = .none

        let monthYearFmt = DateFormatter()
        monthYearFmt.calendar = calendar
        monthYearFmt.timeZone = calendar.timeZone
        monthYearFmt.dateFormat = "MMM yyyy"

        return bucketIntervals.map { interval in
            let bucketEntries = entries.filter { entry in
                entry.date >= interval.start && entry.date < interval.end
            }
            let segments = buildSegments(for: bucketEntries)

            let label: String
            let rangeLabel: String
            switch range {
            case .sevenDays, .thirtyDays:
                label = shortDayFmt.string(from: interval.start)
                rangeLabel = fullDateFmt.string(from: interval.start)
            case .threeMonths:
                label = shortDayFmt.string(from: interval.start)
                let displayEnd = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
                rangeLabel = "\(fullDateFmt.string(from: interval.start)) – \(fullDateFmt.string(from: max(interval.start, displayEnd)))"
            case .oneYear:
                label = monthFmt.string(from: interval.start)
                rangeLabel = monthYearFmt.string(from: interval.start)
            }

            return MoodOverTimeBucket(
                bucketStart: interval.start,
                bucketEnd: interval.end,
                label: label,
                rangeLabel: rangeLabel,
                entries: bucketEntries,
                segments: segments
            )
        }
    }

    private static func generateIntervals(
        range: AnalyticsDateRange,
        bounds: DateRangeBounds,
        calendar: Calendar
    ) -> [(start: Date, end: Date)] {
        var intervals: [(start: Date, end: Date)] = []
        let endExclusive = bounds.end.addingTimeInterval(0.001)

        switch range {
        case .sevenDays, .thirtyDays:
            var cursor = calendar.startOfDay(for: bounds.start)
            let todayStart = calendar.startOfDay(for: bounds.end)
            while cursor <= todayStart {
                let next = calendar.date(byAdding: .day, value: 1, to: cursor) ?? cursor.addingTimeInterval(86400)
                intervals.append((start: cursor, end: min(next, endExclusive)))
                cursor = next
            }

        case .threeMonths:
            // Weekly buckets overlapping [bounds.start, bounds.end], preserving partial start/end weeks
            var cursor = bounds.start
            while cursor <= bounds.end {
                let weekInterval = calendar.dateInterval(of: .weekOfYear, for: cursor)
                let weekEnd = weekInterval?.end ?? (calendar.date(byAdding: .day, value: 7, to: cursor) ?? cursor.addingTimeInterval(7 * 86400))
                let clampedEnd = min(weekEnd, endExclusive)
                intervals.append((start: cursor, end: clampedEnd))
                cursor = weekEnd
            }

        case .oneYear:
            // Monthly buckets overlapping [bounds.start, bounds.end], preserving partial start/end months
            var cursor = bounds.start
            while cursor <= bounds.end {
                let monthInterval = calendar.dateInterval(of: .month, for: cursor)
                let monthEnd = monthInterval?.end ?? (calendar.date(byAdding: .month, value: 1, to: cursor) ?? cursor.addingTimeInterval(30 * 86400))
                let clampedEnd = min(monthEnd, endExclusive)
                intervals.append((start: cursor, end: clampedEnd))
                cursor = monthEnd
            }
        }

        return intervals
    }

    private static func buildSegments(for entries: [MoodEntry]) -> [MoodOverTimeSegment] {
        guard !entries.isEmpty else { return [] }
        let total = entries.count
        let grouped = Dictionary(grouping: entries) { $0.resolvedMood.spectrumCategory }

        // Stable category stacking order
        let nonEmpty = SpectrumMoodCategory.allCases.compactMap { cat -> (category: SpectrumMoodCategory, count: Int)? in
            let c = grouped[cat]?.count ?? 0
            return c > 0 ? (cat, c) : nil
        }

        var floored = nonEmpty.map { Int(floor((Double($0.count) / Double(total)) * 100.0)) }
        let remainders = nonEmpty.enumerated().map { idx, item -> (index: Int, remainder: Double, count: Int) in
            let exact = (Double(item.count) / Double(total)) * 100.0
            return (idx, exact - Double(floored[idx]), item.count)
        }
        var deficit = max(0, 100 - floored.reduce(0, +))
        let sorted = remainders.sorted { lhs, rhs in
            if abs(lhs.remainder - rhs.remainder) > 1e-9 { return lhs.remainder > rhs.remainder }
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return lhs.index < rhs.index
        }
        var ptr = 0
        while deficit > 0 && !sorted.isEmpty {
            floored[sorted[ptr % sorted.count].index] += 1
            deficit -= 1
            ptr += 1
        }

        var running: Double = 0
        return nonEmpty.enumerated().map { idx, item in
            let pct = floored[idx]
            let start = running
            let end = running + Double(pct)
            running = end
            return MoodOverTimeSegment(
                category: item.category,
                count: item.count,
                percentage: pct,
                startPercent: start,
                endPercent: end
            )
        }
    }
}

// MARK: - Mood Overview Models & Largest-Remainder Rounding
struct MoodOverviewContributor: Identifiable, Equatable {
    let emoji: String
    let name: String
    let count: Int
    var id: String { "\(emoji)-\(name)" }
}

struct MoodOverviewCategoryStat: Identifiable, Equatable {
    let category: SpectrumMoodCategory
    let count: Int
    let percentage: Int
    let contributors: [MoodOverviewContributor]
    var id: SpectrumMoodCategory { category }
}

struct MoodOverviewSummary: Equatable {
    let totalCheckIns: Int
    let daysLogged: Int
    let categories: [MoodOverviewCategoryStat]

    static func build(from entries: [MoodEntry], daysLogged: Int) -> MoodOverviewSummary {
        guard !entries.isEmpty else {
            return MoodOverviewSummary(totalCheckIns: 0, daysLogged: 0, categories: [])
        }

        let total = entries.count
        let grouped = Dictionary(grouping: entries) { $0.resolvedMood.spectrumCategory }

        let allCasesOrder = Dictionary(uniqueKeysWithValues: SpectrumMoodCategory.allCases.enumerated().map { ($1, $0) })
        let nonEmpty = grouped.compactMap { category, catEntries -> (category: SpectrumMoodCategory, entries: [MoodEntry])? in
            guard !catEntries.isEmpty else { return nil }
            return (category, catEntries)
        }
        .sorted { lhs, rhs in
            if lhs.entries.count != rhs.entries.count {
                return lhs.entries.count > rhs.entries.count
            }
            return (allCasesOrder[lhs.category] ?? 0) < (allCasesOrder[rhs.category] ?? 0)
        }

        // Largest Remainder Method so displayed whole-number percentages always total 100%
        var floored = nonEmpty.map { item -> Int in
            let exact = (Double(item.entries.count) / Double(total)) * 100.0
            return Int(floor(exact))
        }
        let remainders = nonEmpty.enumerated().map { idx, item -> (index: Int, remainder: Double, count: Int) in
            let exact = (Double(item.entries.count) / Double(total)) * 100.0
            return (idx, exact - Double(floored[idx]), item.entries.count)
        }
        var deficit = max(0, 100 - floored.reduce(0, +))
        let sortedForRemainder = remainders.sorted { lhs, rhs in
            if abs(lhs.remainder - rhs.remainder) > 1e-9 {
                return lhs.remainder > rhs.remainder
            }
            if lhs.count != rhs.count {
                return lhs.count > rhs.count
            }
            return lhs.index < rhs.index
        }
        var ptr = 0
        while deficit > 0 && !sortedForRemainder.isEmpty {
            let targetIdx = sortedForRemainder[ptr % sortedForRemainder.count].index
            floored[targetIdx] += 1
            deficit -= 1
            ptr += 1
        }

        let categoryStats: [MoodOverviewCategoryStat] = nonEmpty.enumerated().map { idx, item in
            let contributorGroups = Dictionary(grouping: item.entries) { entry -> String in
                let r = entry.resolvedMood
                return "\(r.displayEmoji)||\(r.displayName)"
            }
            let contributors = contributorGroups.map { key, groupEntries -> MoodOverviewContributor in
                let parts = key.components(separatedBy: "||")
                let emoji = parts.first ?? item.category.emoji
                let name = parts.count > 1 ? parts[1] : item.category.displayName
                return MoodOverviewContributor(emoji: emoji, name: name, count: groupEntries.count)
            }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.name < rhs.name
            }

            return MoodOverviewCategoryStat(
                category: item.category,
                count: item.entries.count,
                percentage: floored[idx],
                contributors: contributors
            )
        }

        return MoodOverviewSummary(
            totalCheckIns: total,
            daysLogged: daysLogged,
            categories: categoryStats
        )
    }
}
