import Foundation

/// Centralized, configurable product heuristic thresholds for Mood Connections.
/// These are descriptive heuristics and not guarantees of statistical significance.
struct MoodConnectionThresholds: Equatable {
    let minimumFrequencyEntries: Int
    let minimumComparisonEntries: Int
    let minimumComparisonDistinctDays: Int
    let minimumOtherEntriesForComparison: Int
    let minimumOtherDistinctDaysForComparison: Int

    static let `default` = MoodConnectionThresholds(
        minimumFrequencyEntries: 5,
        minimumComparisonEntries: 10,
        minimumComparisonDistinctDays: 5,
        minimumOtherEntriesForComparison: 10,
        minimumOtherDistinctDaysForComparison: 5
    )
}

enum MoodConnectionSufficiencyTier: Int, Equatable, Comparable {
    /// 1–4 associated entries: count only.
    case countOnly = 0
    /// 5–9 associated entries, or insufficient distinct days / comparison data:
    /// descriptive frequency without comparative conclusions.
    case descriptiveFrequency = 1
    /// 10+ associated entries across 5+ distinct days AND comparison group has 10+ entries across 5+ distinct days.
    case descriptiveComparison = 2

    static func < (lhs: MoodConnectionSufficiencyTier, rhs: MoodConnectionSufficiencyTier) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

struct MoodConnectionCategoryStat: Identifiable, Equatable {
    let category: SpectrumMoodCategory
    let count: Int
    let percentage: Int
    let comparisonCount: Int
    let comparisonPercentage: Int

    var id: String { category.rawValue }
}

struct MoodConnectionSummary: Identifiable {
    let tag: MoodTag
    let associatedEntries: [MoodEntry]
    let distinctDaysCount: Int
    let comparisonEntriesCount: Int
    let comparisonDistinctDaysCount: Int
    let distribution: [MoodConnectionCategoryStat]
    let dominantCategories: [SpectrumMoodCategory]
    let sufficiencyTier: MoodConnectionSufficiencyTier

    var id: MoodTag { tag }
    var entryCount: Int { associatedEntries.count }
    var hasTie: Bool { dominantCategories.count > 1 }

    /// Dominant mood when data sufficiency allows descriptive frequency (>= 5 entries).
    var primaryCategory: SpectrumMoodCategory? {
        sufficiencyTier >= .descriptiveFrequency ? dominantCategories.first : nil
    }

    var dominantDisplayText: String? {
        guard sufficiencyTier >= .descriptiveFrequency, !dominantCategories.isEmpty else { return nil }
        return Self.joinCategoryNames(dominantCategories)
    }

    var rowSubtitleText: String {
        guard let names = dominantDisplayText else {
            return entryCountText
        }
        return L10n.format("%@ · Mostly %@", entryCountText, names)
    }

    var entryCountText: String {
        entryCount == 1 ? L10n.string("1 check-in") : L10n.format("%lld check-ins", entryCount)
    }

    var distinctDaysText: String {
        distinctDaysCount == 1 ? L10n.string("1 day") : L10n.format("%lld days", distinctDaysCount)
    }

    var descriptiveSummaryText: String {
        switch sufficiencyTier {
        case .countOnly:
            return L10n.format("Logged in %@ across %@. Log a few more check-ins with this tag to surface mood patterns.", entryCountText, distinctDaysText)

        case .descriptiveFrequency:
            guard let top = dominantCategories.first,
                  let topStat = distribution.first(where: { $0.category == top }) else {
                return L10n.format("Logged in %@ across %@.", entryCountText, distinctDaysText)
            }
            if hasTie {
                let names = Self.joinCategoryNames(dominantCategories)
                return L10n.format("%@ each appeared in %lld of your %lld %@ check-ins.", names, topStat.count, entryCount, tag.name)
            }
            return L10n.format("%@ appeared in %lld of your %lld %@ check-ins.", top.displayName, topStat.count, entryCount, tag.name)

        case .descriptiveComparison:
            guard let top = dominantCategories.first,
                  let topStat = distribution.first(where: { $0.category == top }) else {
                return L10n.format("Logged in %@ across %@.", entryCountText, distinctDaysText)
            }
            if hasTie {
                let names = Self.joinCategoryNames(dominantCategories)
                return L10n.format("%@ each appeared in %lld of your %lld %@ check-ins across %@.", names, topStat.count, entryCount, tag.name, distinctDaysText)
            }
            return L10n.format("%@ appeared in %lld of your %lld %@ check-ins, compared with %lld%% of your other check-ins without this tag.", top.displayName, topStat.count, entryCount, tag.name, topStat.comparisonPercentage)
        }
    }

    private static func joinCategoryNames(_ categories: [SpectrumMoodCategory]) -> String {
        let names = categories.map(\.displayName)
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return L10n.format("%@ & %@", names[0], names[1])
        default:
            let prefix = names.dropLast().joined(separator: ", ")
            return L10n.format("%@ & %@", prefix, names.last!)
        }
    }
}

enum MoodConnectionsAnalyzer {
    static func analyze(
        entries: [MoodEntry],
        calendar: Calendar = .current,
        thresholds: MoodConnectionThresholds = .default
    ) -> [MoodConnectionSummary] {
        guard !entries.isEmpty else { return [] }

        var results: [MoodConnectionSummary] = []

        for tag in MoodTag.allCases {
            var associated: [MoodEntry] = []
            var withoutTag: [MoodEntry] = []

            for entry in entries {
                // Use Set-style membership check so duplicate tags on one entry never double-count.
                if entry.tags.contains(tag) {
                    associated.append(entry)
                } else {
                    withoutTag.append(entry)
                }
            }

            guard !associated.isEmpty else { continue }

            let sortedAssociated = associated.sorted { $0.date > $1.date }
            let distinctDays = Set(associated.map { calendar.startOfDay(for: $0.date) }).count
            let comparisonDistinctDays = Set(withoutTag.map { calendar.startOfDay(for: $0.date) }).count

            let tier = resolveTier(
                associatedCount: associated.count,
                associatedDistinctDays: distinctDays,
                comparisonCount: withoutTag.count,
                comparisonDistinctDays: comparisonDistinctDays,
                thresholds: thresholds
            )

            let assocPercentages = roundedPercentages(for: associated)
            let compPercentages = roundedPercentages(for: withoutTag)

            let assocCounts = categoryCounts(for: associated)
            let compCounts = categoryCounts(for: withoutTag)

            let orderedCategories = SpectrumMoodCategory.allCases.filter { (assocCounts[$0] ?? 0) > 0 }
                .sorted { lhs, rhs in
                    let lc = assocCounts[lhs] ?? 0
                    let rc = assocCounts[rhs] ?? 0
                    if lc != rc { return lc > rc }
                    return SpectrumMoodCategory.allCases.firstIndex(of: lhs)! < SpectrumMoodCategory.allCases.firstIndex(of: rhs)!
                }

            let distribution = orderedCategories.map { category in
                MoodConnectionCategoryStat(
                    category: category,
                    count: assocCounts[category] ?? 0,
                    percentage: assocPercentages[category] ?? 0,
                    comparisonCount: compCounts[category] ?? 0,
                    comparisonPercentage: compPercentages[category] ?? 0
                )
            }

            let maxCount = distribution.first?.count ?? 0
            let dominant = maxCount > 0
                ? distribution.filter { $0.count == maxCount }.map(\.category)
                : []

            results.append(
                MoodConnectionSummary(
                    tag: tag,
                    associatedEntries: sortedAssociated,
                    distinctDaysCount: distinctDays,
                    comparisonEntriesCount: withoutTag.count,
                    comparisonDistinctDaysCount: comparisonDistinctDays,
                    distribution: distribution,
                    dominantCategories: dominant,
                    sufficiencyTier: tier
                )
            )
        }

        // Rank by check-in count, then distinct days, then tag name — never by Happy % alone.
        return results.sorted { lhs, rhs in
            if lhs.entryCount != rhs.entryCount {
                return lhs.entryCount > rhs.entryCount
            }
            if lhs.distinctDaysCount != rhs.distinctDaysCount {
                return lhs.distinctDaysCount > rhs.distinctDaysCount
            }
            return lhs.tag.name < rhs.tag.name
        }
    }

    private static func resolveTier(
        associatedCount: Int,
        associatedDistinctDays: Int,
        comparisonCount: Int,
        comparisonDistinctDays: Int,
        thresholds: MoodConnectionThresholds
    ) -> MoodConnectionSufficiencyTier {
        guard associatedCount >= thresholds.minimumFrequencyEntries else {
            return .countOnly
        }
        let hasSufficientAssociated = associatedCount >= thresholds.minimumComparisonEntries
            && associatedDistinctDays >= thresholds.minimumComparisonDistinctDays
        let hasSufficientComparison = comparisonCount >= thresholds.minimumOtherEntriesForComparison
            && comparisonDistinctDays >= thresholds.minimumOtherDistinctDaysForComparison

        if hasSufficientAssociated && hasSufficientComparison {
            return .descriptiveComparison
        }
        return .descriptiveFrequency
    }

    private static func categoryCounts(for entries: [MoodEntry]) -> [SpectrumMoodCategory: Int] {
        var counts: [SpectrumMoodCategory: Int] = [:]
        for entry in entries {
            let category = entry.resolvedMood.spectrumCategory
            counts[category, default: 0] += 1
        }
        return counts
    }

    private static func roundedPercentages(for entries: [MoodEntry]) -> [SpectrumMoodCategory: Int] {
        guard !entries.isEmpty else { return [:] }
        let total = Double(entries.count)
        let counts = categoryCounts(for: entries)
        let active = SpectrumMoodCategory.allCases.filter { (counts[$0] ?? 0) > 0 }

        var raw: [(category: SpectrumMoodCategory, floorVal: Int, remainder: Double)] = active.map { cat in
            let exact = (Double(counts[cat] ?? 0) / total) * 100.0
            let floored = Int(floor(exact))
            return (cat, floored, exact - Double(floored))
        }

        let remaining = 100 - raw.reduce(0) { $0 + $1.floorVal }
        let ranked = raw.indices.sorted {
            let a = raw[$0], b = raw[$1]
            if a.remainder != b.remainder { return a.remainder > b.remainder }
            return (counts[a.category] ?? 0) > (counts[b.category] ?? 0)
        }
        for i in 0..<min(remaining, ranked.count) {
            raw[ranked[i]].floorVal += 1
        }

        var dict: [SpectrumMoodCategory: Int] = [:]
        for item in raw {
            dict[item.category] = item.floorVal
        }
        return dict
    }
}
