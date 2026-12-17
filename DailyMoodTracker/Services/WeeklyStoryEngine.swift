import Foundation

enum WeeklyStorySlideKind: String, Equatable {
    case weekInReview
    case checkIns
    case emotionalMix
    case whatChanged
    case connections
    case reflection
}

struct WeeklyStorySlide: Identifiable {
    let id: String
    let kind: WeeklyStorySlideKind
    let title: String
    let subtitle: String?
    let body: String
    let highlightEmoji: String?
    let metrics: [MoodPatternMetricRow]
    let distribution: [MoodOverviewCategoryStat]
    let reflectionPrompt: String?
}

struct WeeklyStoryReport {
    let weekIdentifier: String
    let intervalStart: Date
    let intervalEnd: Date
    let formattedInterval: String
    let currentEntries: [MoodEntry]
    let previousEntries: [MoodEntry]
    let entryCount: Int
    let distinctDaysCount: Int
    let distinctEmotionsCount: Int
    let dominantCategory: SpectrumMoodCategory?
    let slides: [WeeklyStorySlide]
    let summaryHeadline: String
    let summarySubtitle: String
}

enum WeeklyStoryEngine {
    static let reflectionPrompts: [String] = [
        "What helped you feel more at ease this week?",
        "What would you like to remember about this week?",
        "Which small moment felt most grounding this week?"
    ]

    static func build(
        allEntries: [MoodEntry],
        userName: String = "",
        referenceDate now: Date = Date(),
        calendar: Calendar = .current
    ) -> WeeklyStoryReport {
        let dataset = AnalyticsPeriodDataset.build(
            from: allEntries,
            range: .sevenDays,
            referenceDate: now,
            calendar: calendar
        )
        let current = dataset.currentEntries
        let previous = dataset.previousEntries
        let overview = dataset.moodOverview()
        let interval = AnalyticsDateRange.sevenDays.formattedInterval(referenceDate: now, calendar: calendar)

        let weekComp = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        let weekId = "\(weekComp.yearForWeekOfYear ?? 2026)-W\(weekComp.weekOfYear ?? 1)"

        let distinctEmotions = overview.categories.count
        let dominant = overview.categories.first?.category

        var slides: [WeeklyStorySlide] = []

        // Slide 1 — Your week in review (always shown)
        let trimmedName = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        let greetingPrefix = trimmedName.isEmpty ? "Here is" : "\(trimmedName), here is"
        let reviewBody: String
        if current.isEmpty {
            reviewBody = "\(greetingPrefix) a quiet space for your weekly recap. Log a few check-ins next week to see your patterns unfold."
        } else {
            reviewBody = "\(greetingPrefix) a look back at the moments you checked in with yourself this week."
        }
        slides.append(
            WeeklyStorySlide(
                id: "slide-review",
                kind: .weekInReview,
                title: "Your week in review",
                subtitle: interval,
                body: reviewBody,
                highlightEmoji: dominant?.emoji ?? "🌿",
                metrics: [],
                distribution: [],
                reflectionPrompt: nil
            )
        )

        // Slide 2 — Your check-ins (hidden if 0 entries)
        if !current.isEmpty {
            let entryWord = current.count == 1 ? "check-in" : "check-ins"
            let dayWord = dataset.daysLogged == 1 ? "day" : "days"
            let emotionWord = distinctEmotions == 1 ? "emotion" : "different emotions"
            slides.append(
                WeeklyStorySlide(
                    id: "slide-checkins",
                    kind: .checkIns,
                    title: "Your check-ins",
                    subtitle: interval,
                    body: "You paused to log \(current.count) \(entryWord) across \(dataset.daysLogged) \(dayWord), noticing \(distinctEmotions) \(emotionWord).",
                    highlightEmoji: nil,
                    metrics: [
                        MoodPatternMetricRow(label: "Check-ins logged", value: "\(current.count)", category: nil),
                        MoodPatternMetricRow(label: "Days logged", value: "\(dataset.daysLogged) of 7", category: nil),
                        MoodPatternMetricRow(label: "Different emotions", value: "\(distinctEmotions)", category: nil)
                    ],
                    distribution: [],
                    reflectionPrompt: nil
                )
            )
        }

        // Slide 3 — Your emotional mix (hidden if no categories)
        var mentionedCategory: SpectrumMoodCategory? = nil
        if !overview.categories.isEmpty {
            let top = overview.categories[0]
            mentionedCategory = top.category
            let mixBody: String
            if overview.categories.count >= 2 {
                let second = overview.categories[1]
                mixBody = "\(top.category.displayName) (\(top.percentage)%) and \(second.category.displayName) (\(second.percentage)%) made up most of your logged check-ins."
            } else {
                mixBody = "\(top.category.displayName) was the emotion you logged across your check-ins this week."
            }
            slides.append(
                WeeklyStorySlide(
                    id: "slide-mix",
                    kind: .emotionalMix,
                    title: "Your emotional mix",
                    subtitle: "Share of logged check-ins",
                    body: mixBody,
                    highlightEmoji: top.category.emoji,
                    metrics: [],
                    distribution: overview.categories,
                    reflectionPrompt: nil
                )
            )
        }

        // Slide 4 — What changed (only when comparable previous-week data exists)
        let allPatterns = dataset.patterns(
            excludedTags: [],
            thresholds: MoodPatternThresholds(
                minimumTimeSlotEntries: 3,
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
                minimumActivityPatternEntries: 3,
                minimumActivityPatternDistinctDays: 2,
                maxObservations: 5
            )
        )

        if let periodChange = allPatterns.first(where: { $0.type == .periodChange }) {
            slides.append(
                WeeklyStorySlide(
                    id: "slide-changed",
                    kind: .whatChanged,
                    title: "What changed",
                    subtitle: "Compared with the previous week",
                    body: periodChange.message,
                    highlightEmoji: periodChange.iconEmoji,
                    metrics: periodChange.metrics,
                    distribution: [],
                    reflectionPrompt: nil
                )
            )
        }

        // Slide 5 — Mood connections (reuse Task 08 & Task 09 without repeating Slide 3/4)
        let connections = dataset.moodConnections()
        if let topConn = connections.first(where: { $0.sufficiencyTier >= .descriptiveFrequency }) {
            slides.append(
                WeeklyStorySlide(
                    id: "slide-connections",
                    kind: .connections,
                    title: "Mood connections",
                    subtitle: "\(topConn.tag.icon) \(topConn.tag.name)",
                    body: topConn.descriptiveSummaryText,
                    highlightEmoji: topConn.primaryCategory?.emoji,
                    metrics: [
                        MoodPatternMetricRow(
                            label: "\(topConn.tag.name) check-ins",
                            value: "\(topConn.entryCount) across \(topConn.distinctDaysText)",
                            category: topConn.primaryCategory
                        )
                    ],
                    distribution: [],
                    reflectionPrompt: nil
                )
            )
        } else if let timePattern = allPatterns.first(where: {
            $0.type == .timeOfDay && $0.accentCategory != mentionedCategory
        }) ?? allPatterns.first(where: { $0.type == .timeOfDay }) {
            slides.append(
                WeeklyStorySlide(
                    id: "slide-connections",
                    kind: .connections,
                    title: "Mood connections",
                    subtitle: timePattern.title,
                    body: timePattern.message,
                    highlightEmoji: timePattern.iconEmoji,
                    metrics: timePattern.metrics,
                    distribution: [],
                    reflectionPrompt: nil
                )
            )
        }

        // Slide 6 — A moment to reflect (always shown)
        let weekNumber = abs(weekComp.weekOfYear ?? 0)
        let prompt = reflectionPrompts[weekNumber % reflectionPrompts.count]
        slides.append(
            WeeklyStorySlide(
                id: "slide-reflect",
                kind: .reflection,
                title: "A moment to reflect",
                subtitle: "Optional & private to you",
                body: "Take a quiet breath before closing your weekly story.",
                highlightEmoji: "🌿",
                metrics: [],
                distribution: [],
                reflectionPrompt: prompt
            )
        )

        let summaryHeadline = "Your Weekly Story"
        let summarySubtitle: String
        if current.isEmpty {
            summarySubtitle = "Tap to view your weekly story for \(interval)."
        } else if let dom = dominant {
            summarySubtitle = "\(current.count) \(current.count == 1 ? "check-in" : "check-ins") this week · \(dom.displayName) appeared most often."
        } else {
            summarySubtitle = "\(current.count) \(current.count == 1 ? "check-in" : "check-ins") logged this week."
        }

        return WeeklyStoryReport(
            weekIdentifier: weekId,
            intervalStart: dataset.bounds.start,
            intervalEnd: dataset.bounds.end,
            formattedInterval: interval,
            currentEntries: current,
            previousEntries: previous,
            entryCount: current.count,
            distinctDaysCount: dataset.daysLogged,
            distinctEmotionsCount: distinctEmotions,
            dominantCategory: dominant,
            slides: slides,
            summaryHeadline: summaryHeadline,
            summarySubtitle: summarySubtitle
        )
    }

    /// Validates any backend-generated WeeklyStoryResponse against actual local weekly data.
    /// Rejects stale or inconsistent counts/moods so local and server summaries never disagree.
    static func validateBackendSummary(
        _ response: WeeklyStoryResponse?,
        against report: WeeklyStoryReport
    ) -> WeeklyStoryResponse? {
        guard let response else { return nil }
        guard response.entryCount == report.entryCount else { return nil }
        guard !response.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        if report.entryCount > 0 {
            let normalizedTop = response.topMood.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let validMoods = Set(report.currentEntries.map { $0.resolvedMood.spectrumCategory.rawValue.lowercased() })
            guard validMoods.contains(normalizedTop) else { return nil }
        }
        return response
    }
}
