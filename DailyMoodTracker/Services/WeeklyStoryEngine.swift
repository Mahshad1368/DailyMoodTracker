import Foundation

enum WeeklyStorySlideKind: String, Equatable {
    case personalOpening
    case feelingOfWeek
    case somethingInteresting
    case memoryFromWeek
    case whatChanged
    case personalReflection
    case shareableRecap
}

enum WeeklyStoryTheme: String, Equatable {
    case amazing
    case happy
    case calm
    case neutral
    case sad
    case anxious
    case angry
    case tired
    case mixed
    case empty

    init(category: SpectrumMoodCategory) {
        switch category {
        case .amazing: self = .amazing
        case .happy: self = .happy
        case .calm: self = .calm
        case .neutral: self = .neutral
        case .sad: self = .sad
        case .anxious: self = .anxious
        case .angry: self = .angry
        case .tired: self = .tired
        }
    }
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
    let memoryEntry: MoodEntry?
    let accentCategory: SpectrumMoodCategory?

    init(
        id: String,
        kind: WeeklyStorySlideKind,
        title: String,
        subtitle: String?,
        body: String,
        highlightEmoji: String?,
        metrics: [MoodPatternMetricRow] = [],
        distribution: [MoodOverviewCategoryStat] = [],
        reflectionPrompt: String? = nil,
        memoryEntry: MoodEntry? = nil,
        accentCategory: SpectrumMoodCategory? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.highlightEmoji = highlightEmoji
        self.metrics = metrics
        self.distribution = distribution
        self.reflectionPrompt = reflectionPrompt
        self.memoryEntry = memoryEntry
        self.accentCategory = accentCategory
    }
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
    let secondaryCategory: SpectrumMoodCategory?
    let dominantDisplayEmoji: String?
    let supportingEmojis: [String]
    let theme: WeeklyStoryTheme
    let shareHeadline: String
    let topMoodNames: [String]
    let slides: [WeeklyStorySlide]
    let summaryHeadline: String
    let summarySubtitle: String
}

enum WeeklyStoryEngine {
    static let watchAutoNotes: Set<String> = [
        "Logged from Apple Watch",
        "Von der Apple Watch erfasst",
        "ثبت‌شده از Apple Watch"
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
        let secondary = overview.categories.count >= 2 ? overview.categories[1].category : nil

        let dominantDisplayEmoji = dominant.map { representativeEmoji(for: $0, in: current) }
        let supportingEmojis = buildSupportingEmojis(
            from: overview.categories,
            entries: current,
            excludingPrimary: dominantDisplayEmoji
        )

        let trimmedName = sanitizedUserName(userName)
        let isMixedOrTied = isMixedOrTiedWeek(categories: overview.categories)
        let storyTheme = resolveTheme(
            entryCount: current.count,
            dominant: dominant,
            isMixedOrTied: isMixedOrTied
        )

        var slides: [WeeklyStorySlide] = []

        // 1. Feeling of the Week (Personalized emotional opening — always shown, no charts/tables)
        let feelingSlide = makeFeelingOpeningSlide(
            userName: trimmedName,
            interval: interval,
            overview: overview,
            entryCount: current.count,
            distinctDays: dataset.daysLogged,
            distinctEmotions: distinctEmotions,
            isMixedOrTied: isMixedOrTied,
            dominantEmoji: dominantDisplayEmoji
        )
        slides.append(feelingSlide)

        // 2. Memory from the Week (optional, deterministic photo+note > photo > audio > longest personal note)
        if let memoryEntry = selectMemoryEntry(from: current) {
            slides.append(makeMemorySlide(entry: memoryEntry))
        }

        // 3. Shareable Recap (final slide when entryCount > 0)
        if !current.isEmpty {
            slides.append(
                WeeklyStorySlide(
                    id: "slide-share-recap",
                    kind: .shareableRecap,
                    title: L10n.string("Your week in one frame"),
                    subtitle: interval,
                    body: L10n.string("Save or share a quiet snapshot of your week."),
                    highlightEmoji: dominantDisplayEmoji ?? "🌿",
                    metrics: [],
                    distribution: [],
                    reflectionPrompt: nil,
                    memoryEntry: nil,
                    accentCategory: dominant
                )
            )
        }

        let summaryHeadline = L10n.string("Your Weekly Story")
        let summarySubtitle = summarySubtitle(
            entryCount: current.count,
            dominantCategory: dominant,
            formattedInterval: interval
        )
        let topMoodNames = overview.categories.prefix(3).map(\.category.displayName)
        let cardHeadline = shareCardHeadline(for: storyTheme)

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
            secondaryCategory: secondary,
            dominantDisplayEmoji: dominantDisplayEmoji,
            supportingEmojis: supportingEmojis,
            theme: storyTheme,
            shareHeadline: cardHeadline,
            topMoodNames: topMoodNames,
            slides: slides,
            summaryHeadline: summaryHeadline,
            summarySubtitle: summarySubtitle
        )
    }

    // MARK: - Slide Builders

    private static func makeFeelingOpeningSlide(
        userName: String?,
        interval: String,
        overview: MoodOverviewSummary,
        entryCount: Int,
        distinctDays: Int,
        distinctEmotions: Int,
        isMixedOrTied: Bool,
        dominantEmoji: String?
    ) -> WeeklyStorySlide {
        let difficultCategories: Set<SpectrumMoodCategory> = [.sad, .anxious, .angry, .tired]
        let baseTitle: String
        let body: String
        let top = overview.categories.first

        if entryCount == 0 || top == nil {
            if let name = userName {
                baseTitle = L10n.format("A quiet pause, %@", name)
            } else {
                baseTitle = L10n.string("A quiet pause")
            }
            body = L10n.string("No check-ins were logged this week. Whenever you're ready, a single tap is enough to begin.")
            return WeeklyStorySlide(
                id: "slide-feeling",
                kind: .feelingOfWeek,
                title: baseTitle,
                subtitle: interval,
                body: body,
                highlightEmoji: dominantEmoji ?? "🌿",
                metrics: [],
                distribution: [],
                reflectionPrompt: nil,
                memoryEntry: nil,
                accentCategory: nil
            )
        }

        let primary = top!
        if entryCount == 1 {
            baseTitle = L10n.string("One moment noticed")
            body = L10n.format("You checked in once this week and noticed %@.", primary.category.displayName)
        } else if distinctDays == 1 {
            baseTitle = L10n.string("A single day of check-ins")
            if distinctEmotions == 1 {
                body = L10n.format("You logged %@ across %lld check-ins on one day.", primary.category.displayName, entryCount)
            } else {
                body = L10n.format("Across %lld check-ins on one day, %@ appeared most.", entryCount, primary.category.displayName)
            }
        } else if isMixedOrTied && overview.categories.count >= 2 {
            baseTitle = L10n.string("A mix of feelings")
            let second = overview.categories[1]
            if primary.count == second.count || abs(primary.percentage - second.percentage) <= 5 {
                body = L10n.format(
                    "%@ and %@ shared the space this week, showing up almost equally.",
                    primary.category.displayName,
                    second.category.displayName
                )
            } else {
                body = L10n.format(
                    "You moved through %lld different emotions this week, with %@ and %@ appearing most often.",
                    distinctEmotions,
                    primary.category.displayName,
                    second.category.displayName
                )
            }
        } else if difficultCategories.contains(primary.category) {
            switch primary.category {
            case .sad:
                baseTitle = L10n.string("A heavier week")
                body = L10n.string("Sadness showed up most often this week. Noticing heavy moments without judging them takes quiet strength.")
            case .anxious:
                baseTitle = L10n.string("A lot on your mind")
                body = L10n.string("Anxiety appeared most often this week. You paused to check in with yourself even when things felt unsettled.")
            case .angry:
                baseTitle = L10n.string("Strong feelings this week")
                body = L10n.string("Frustration or anger came up most often this week. Giving those feelings a place to land is a meaningful step.")
            case .tired:
                baseTitle = L10n.string("A low-energy week")
                body = L10n.string("Tiredness showed up most often this week. Your check-ins reflect a week that may have asked a lot of your energy.")
            default:
                baseTitle = L10n.string("The feeling of your week")
                body = L10n.format("%@ appeared most often this week.", primary.category.displayName)
            }
        } else {
            switch primary.category {
            case .amazing:
                baseTitle = L10n.string("A bright, uplifted week")
            case .happy:
                baseTitle = L10n.string("Warmth led your week")
            case .calm:
                baseTitle = L10n.string("A steady, calm week")
            case .neutral:
                baseTitle = L10n.string("A quiet, grounded week")
            default:
                baseTitle = L10n.string("The feeling of your week")
            }

            if overview.categories.count >= 2 {
                body = L10n.format(
                    "%@ appeared most often this week, alongside moments of %@.",
                    primary.category.displayName,
                    overview.categories[1].category.displayName
                )
            } else {
                body = L10n.format(
                    "%@ was the feeling you noticed across your check-ins this week.",
                    primary.category.displayName
                )
            }
        }

        let personalizedTitle: String
        if let name = userName {
            personalizedTitle = L10n.format("Hey %@ — %@", name, baseTitle)
        } else {
            personalizedTitle = baseTitle
        }

        return WeeklyStorySlide(
            id: "slide-feeling",
            kind: .feelingOfWeek,
            title: personalizedTitle,
            subtitle: interval,
            body: body,
            highlightEmoji: dominantEmoji ?? primary.category.emoji,
            metrics: [],
            distribution: [],
            reflectionPrompt: nil,
            memoryEntry: nil,
            accentCategory: primary.category
        )
    }

    static func shareCardHeadline(for theme: WeeklyStoryTheme) -> String {
        switch theme {
        case .amazing:
            return L10n.string("I carried bright energy this week.")
        case .happy:
            return L10n.string("I found little moments of joy.")
        case .calm:
            return L10n.string("I stayed steady and at ease.")
        case .neutral:
            return L10n.string("I moved gently through my days.")
        case .sad:
            return L10n.string("I held space for heavier days.")
        case .anxious:
            return L10n.string("I paused to breathe through a lot.")
        case .angry:
            return L10n.string("I honored what felt intense.")
        case .tired:
            return L10n.string("I listened when I needed rest.")
        case .mixed:
            return L10n.string("A week of many feelings.")
        case .empty:
            return L10n.string("A quiet pause for myself.")
        }
    }

    private static func makeMemorySlide(entry: MoodEntry) -> WeeklyStorySlide {
        let category = entry.resolvedMood.spectrumCategory
        return WeeklyStorySlide(
            id: "slide-memory",
            kind: .memoryFromWeek,
            title: L10n.string("A memory from this week"),
            subtitle: entry.formattedDateTime,
            body: L10n.string("A small moment you captured along the way."),
            highlightEmoji: entry.displayEmoji,
            memoryEntry: entry,
            accentCategory: category
        )
    }

    private static func makeReflectionSlide(
        theme: WeeklyStoryTheme,
        dominant: SpectrumMoodCategory?
    ) -> WeeklyStorySlide {
        WeeklyStorySlide(
            id: "slide-reflect",
            kind: .personalReflection,
            title: L10n.string("A moment to reflect"),
            subtitle: L10n.string("Optional & private to you"),
            body: L10n.string("Take a quiet breath. You can jot down a thought or skip ahead."),
            highlightEmoji: "🌿",
            reflectionPrompt: reflectionQuestion(for: theme),
            accentCategory: dominant ?? .calm
        )
    }

    // MARK: - Deterministic Helpers

    static func selectMemoryEntry(from entries: [MoodEntry]) -> MoodEntry? {
        let eligible = entries.filter { entry in
            entry.hasPhoto || entry.hasAudio || !personalNoteText(for: entry).isEmpty
        }
        guard !eligible.isEmpty else { return nil }

        func rank(for entry: MoodEntry) -> Int {
            let hasNote = !personalNoteText(for: entry).isEmpty
            if entry.hasPhoto && hasNote { return 4 }
            if entry.hasPhoto { return 3 }
            if entry.hasAudio { return 2 }
            return 1
        }

        return eligible.max { lhs, rhs in
            let lRank = rank(for: lhs)
            let rRank = rank(for: rhs)
            if lRank != rRank { return lRank < rRank }

            if lRank == 1 {
                let lLen = personalNoteText(for: lhs).count
                let rLen = personalNoteText(for: rhs).count
                if lLen != rLen { return lLen < rLen }
            }

            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    static func personalNoteText(for entry: MoodEntry) -> String {
        let trimmed = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if watchAutoNotes.contains(trimmed) || trimmed == L10n.string("Logged from Apple Watch") {
            return ""
        }
        return trimmed
    }

    static func reflectionQuestion(for theme: WeeklyStoryTheme) -> String {
        switch theme {
        case .amazing:
            return L10n.string("What sparked the moments that felt brightest this week?")
        case .happy:
            return L10n.string("What small thing brought you a bit of warmth this week?")
        case .calm:
            return L10n.string("What helped you stay grounded and at ease this week?")
        case .neutral:
            return L10n.string("What felt steady or quietly supportive in your days this week?")
        case .sad:
            return L10n.string("What felt heaviest this week, and what would feel gentle right now?")
        case .anxious:
            return L10n.string("What was on your mind most this week, and what helped you breathe?")
        case .angry:
            return L10n.string("What boundary or need was asking for your attention this week?")
        case .tired:
            return L10n.string("Where did your energy go this week, and what kind of rest sounds good?")
        case .mixed:
            return L10n.string("Through all the shifts this week, what moment stands out most to you?")
        case .empty:
            return L10n.string("What would you like to carry gently into the week ahead?")
        }
    }

    private static func sanitizedUserName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.caseInsensitiveCompare("User") == .orderedSame {
            return nil
        }
        return trimmed
    }

    private static func isMixedOrTiedWeek(categories: [MoodOverviewCategoryStat]) -> Bool {
        guard categories.count >= 2 else { return false }
        let top = categories[0]
        let second = categories[1]
        if top.count == second.count || abs(top.percentage - second.percentage) <= 5 {
            return true
        }
        if categories.count >= 4 && top.percentage < 40 {
            return true
        }
        return false
    }

    private static func resolveTheme(
        entryCount: Int,
        dominant: SpectrumMoodCategory?,
        isMixedOrTied: Bool
    ) -> WeeklyStoryTheme {
        guard entryCount > 0, let dominant else { return .empty }
        if isMixedOrTied { return .mixed }
        return WeeklyStoryTheme(category: dominant)
    }

    private static func representativeEmoji(
        for category: SpectrumMoodCategory,
        in entries: [MoodEntry]
    ) -> String {
        let matching = entries.filter { $0.resolvedMood.spectrumCategory == category }
        guard !matching.isEmpty else { return category.emoji }

        var counts: [String: Int] = [:]
        for entry in matching {
            counts[entry.displayEmoji, default: 0] += 1
        }
        return counts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        }?.key ?? category.emoji
    }

    private static func buildSupportingEmojis(
        from categories: [MoodOverviewCategoryStat],
        entries: [MoodEntry],
        excludingPrimary primary: String?
    ) -> [String] {
        var result: [String] = []
        for stat in categories.dropFirst().prefix(3) {
            let emoji = representativeEmoji(for: stat.category, in: entries)
            if emoji != primary && !result.contains(emoji) {
                result.append(emoji)
            }
        }
        return result
    }

    static func summarySubtitle(
        entryCount: Int,
        dominantCategory: SpectrumMoodCategory?,
        formattedInterval: String = ""
    ) -> String {
        if entryCount == 0 {
            return L10n.format("Tap to view your weekly story for %@.", formattedInterval)
        }
        let countText = entryCount == 1 ? L10n.string("1 check-in") : L10n.format("%lld check-ins", entryCount)
        if let dom = dominantCategory {
            return L10n.format("%@ this week · %@ appeared most often.", countText, dom.displayName)
        }
        return L10n.format("%@ logged this week.", countText)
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
