import Foundation

/// Warm, emotionally intelligent, deterministic copy for Your Patterns & Pattern Details.
/// Separates narrative phrasing and reflection prompts from `MoodPatternsEngine` signal detection.
struct PatternCopy: Equatable {
    let headline: String
    let previewSummary: String
    let description: String
    let reflection: String
}

struct InsufficientPatternCopy: Equatable {
    let headline: String
    let description: String
}

enum PatternCopywriter {
    // MARK: - Public API

    static func insufficientDataCopy() -> InsufficientPatternCopy {
        InsufficientPatternCopy(
            headline: L10n.string("We're still getting to know each other"),
            description: L10n.string("A few more check-ins across different days will help gentle patterns emerge naturally.")
        )
    }

    static func composeBatch(signals: [MoodPatternSignal]) -> [MoodPatternObservation] {
        var usedReflectionKeys = Set<String>()
        return signals.map { signal in
            compose(signal: signal, usedReflectionKeys: &usedReflectionKeys)
        }
    }

    static func compose(
        signal: MoodPatternSignal,
        usedReflectionKeys: inout Set<String>
    ) -> MoodPatternObservation {
        let copy = buildCopy(for: signal, usedReflectionKeys: &usedReflectionKeys)
        let metrics = buildMetrics(for: signal)
        let dateRangeText = formatDateRange(start: signal.dateRangeStart, end: signal.dateRangeEnd)

        return MoodPatternObservation(
            id: signal.id,
            type: signal.type,
            headline: copy.headline,
            previewSummary: copy.previewSummary,
            description: copy.description,
            reflection: copy.reflection,
            accentCategory: signal.accentCategory,
            iconEmoji: signal.iconEmoji,
            supportingEntries: signal.supportingEntries,
            distinctDaysCount: signal.distinctDaysCount,
            metrics: metrics,
            dateRangeText: dateRangeText,
            priorityScore: signal.priorityScore
        )
    }

    // MARK: - Copy Composition

    private static func buildCopy(
        for signal: MoodPatternSignal,
        usedReflectionKeys: inout Set<String>
    ) -> PatternCopy {
        let seed = stableHash(signal.id)

        switch signal.payload {
        case let .periodChange(category, _, _, currentPct, _, _, _, isIncrease, _):
            let outOfTen = max(1, min(10, Int(round(Double(currentPct) / 10.0))))
            let headline = periodHeadline(category: category, isIncrease: isIncrease)
            let observation = L10n.format(
                periodObservationFormat(category: category, isIncrease: isIncrease),
                outOfTen
            )
            let meaning = periodMeaning(category: category, isIncrease: isIncrease)
            let reflection = pickReflection(for: category, seed: seed, usedKeys: &usedReflectionKeys)
            return PatternCopy(
                headline: headline,
                previewSummary: observation,
                description: "\(observation) \(meaning)",
                reflection: reflection
            )

        case let .timeOfDay(category, highSlot, lowSlot, _, _, highPct, _, _, _, _):
            let outOfTen = max(1, min(10, Int(round(Double(highPct) / 10.0))))
            let headline = timeHeadline(category: category, slot: highSlot)
            let observation = L10n.format(
                timeObservationFormat(category: category),
                highSlot.localizedInSlotPhrase,
                outOfTen,
                lowSlot.localizedInSlotPhrase
            )
            let meaning = timeMeaning(category: category, slot: highSlot)
            let reflection = pickReflection(for: category, seed: seed, usedKeys: &usedReflectionKeys)
            return PatternCopy(
                headline: headline,
                previewSummary: observation,
                description: "\(observation) \(meaning)",
                reflection: reflection
            )

        case let .dayOfWeek(category, _, weekdayName, _, _, targetPct, _, _, _, _):
            let outOfTen = max(1, min(10, Int(round(Double(targetPct) / 10.0))))
            let headline = L10n.format(weekdayHeadlineFormat(category: category), weekdayName)
            let observation = L10n.format(
                weekdayObservationFormat(category: category),
                weekdayName,
                outOfTen
            )
            let meaning = weekdayMeaning(category: category)
            let reflection = pickReflection(for: category, seed: seed, usedKeys: &usedReflectionKeys)
            return PatternCopy(
                headline: headline,
                previewSummary: observation,
                description: "\(observation) \(meaning)",
                reflection: reflection
            )

        case let .emotionalVariety(categories, _, _, distinctDays, range):
            let count = categories.count
            let headline: String
            let observation: String
            let meaning: String

            if count == 1, let only = categories.first {
                headline = L10n.format("A steady focus on %@", only.displayName)
                observation = range == .sevenDays
                    ? L10n.format("Your check-ins this week stayed close to %@.", only.displayName)
                    : L10n.format("Your check-ins in this period stayed close to %@.", only.displayName)
                meaning = L10n.string("Staying in one emotional tone can be a quiet sign of what has been most present.")
            } else if count <= 3 {
                headline = L10n.format("%lld emotional tones stood out", count)
                observation = range == .sevenDays
                    ? L10n.format("You moved between %lld distinct feelings across %lld days this week.", count, distinctDays)
                    : L10n.format("You moved between %lld distinct feelings across %lld days.", count, distinctDays)
                meaning = L10n.string("A few familiar feelings kept returning as your days unfolded.")
            } else {
                headline = L10n.format("A rich mix of %lld feelings", count)
                observation = range == .sevenDays
                    ? L10n.format("You noticed %lld different emotions across %lld days this week.", count, distinctDays)
                    : L10n.format("You noticed %lld different emotions across %lld days.", count, distinctDays)
                meaning = L10n.string("Giving each shift a name helps you see the full texture of your days.")
            }

            let primaryCategory = categories.first ?? .neutral
            let reflection = pickVarietyReflection(seed: seed, fallbackCategory: primaryCategory, usedKeys: &usedReflectionKeys)
            return PatternCopy(
                headline: headline,
                previewSummary: observation,
                description: "\(observation) \(meaning)",
                reflection: reflection
            )

        case let .activityAssociation(tag, category, count, total, _, distinctDays):
            let headline = L10n.format(activityHeadlineFormat(category: category), tag.name)
            let observation = L10n.format(
                activityObservationFormat(category: category),
                tag.name,
                count,
                total,
                distinctDays
            )
            let meaning = activityMeaning(category: category)
            let reflection = pickReflection(for: category, seed: seed, usedKeys: &usedReflectionKeys)
            return PatternCopy(
                headline: headline,
                previewSummary: observation,
                description: "\(observation) \(meaning)",
                reflection: reflection
            )
        }
    }

    // MARK: - Mood-Specific Headlines & Copy (All 8 SpectrumMoodCategory Values)

    private static func periodHeadline(category: SpectrumMoodCategory, isIncrease: Bool) -> String {
        if isIncrease {
            switch category {
            case .amazing: return L10n.string("More uplifting days stood out lately")
            case .happy: return L10n.string("Brighter moments showed up more lately")
            case .calm: return L10n.string("More calm settled in lately")
            case .neutral: return L10n.string("Steady, even days were more common")
            case .sad: return L10n.string("Heavier moments showed up more lately")
            case .anxious: return L10n.string("Things felt more anxious lately")
            case .angry: return L10n.string("Anger has been showing up more lately")
            case .tired: return L10n.string("You've been feeling more drained lately")
            }
        } else {
            switch category {
            case .amazing: return L10n.string("Fewer peak moments stood out lately")
            case .happy: return L10n.string("Bright moments felt quieter lately")
            case .calm: return L10n.string("Calm felt harder to reach lately")
            case .neutral: return L10n.string("Fewer neutral, in-between days lately")
            case .sad: return L10n.string("Heavier moments eased up lately")
            case .anxious: return L10n.string("Anxious moments eased up lately")
            case .angry: return L10n.string("Fewer moments of anger lately")
            case .tired: return L10n.string("Tiredness eased up a bit lately")
            }
        }
    }

    private static func periodObservationFormat(category: SpectrumMoodCategory, isIncrease: Bool) -> String {
        if isIncrease {
            switch category {
            case .amazing: return "About %lld in 10 of your recent check-ins felt amazing, more than before."
            case .happy: return "About %lld in 10 of your recent check-ins felt happy, up from earlier."
            case .calm: return "About %lld in 10 of your recent check-ins carried calm, more than before."
            case .neutral: return "About %lld in 10 of your recent check-ins felt neutral, more than before."
            case .sad: return "About %lld in 10 of your recent check-ins felt sad, more than earlier."
            case .anxious: return "About %lld in 10 of your recent check-ins carried anxiety, more than before."
            case .angry: return "About %lld in 10 of your recent check-ins carried anger, more than before."
            case .tired: return "About %lld in 10 of your recent check-ins felt tired, more than earlier."
            }
        } else {
            switch category {
            case .amazing: return "About %lld in 10 of your recent check-ins felt amazing, fewer than before."
            case .happy: return "About %lld in 10 of your recent check-ins felt happy, less than earlier."
            case .calm: return "About %lld in 10 of your recent check-ins felt calm, less than before."
            case .neutral: return "About %lld in 10 of your recent check-ins felt neutral, less than before."
            case .sad: return "About %lld in 10 of your recent check-ins felt sad, down from earlier."
            case .anxious: return "About %lld in 10 of your recent check-ins carried anxiety, down from earlier."
            case .angry: return "About %lld in 10 of your recent check-ins carried anger, down from earlier."
            case .tired: return "About %lld in 10 of your recent check-ins felt tired, down from earlier."
            }
        }
    }

    private static func periodMeaning(category: SpectrumMoodCategory, isIncrease: Bool) -> String {
        if isIncrease {
            switch category {
            case .amazing: return L10n.string("Something in your recent days seems to have sparked real energy.")
            case .happy: return L10n.string("A warmer rhythm has been weaving through your recent days.")
            case .calm: return L10n.string("There has been more room for ease and steadiness lately.")
            case .neutral: return L10n.string("Your days have leaned toward a quieter, steady middle ground.")
            case .sad: return L10n.string("It looks like you've been carrying a bit more weight than usual.")
            case .anxious: return L10n.string("Something may have been keeping your mind on edge lately.")
            case .angry: return L10n.string("Something may have been testing your patience lately.")
            case .tired: return L10n.string("Your energy has been asking for a little more gentleness.")
            }
        } else {
            switch category {
            case .amazing: return L10n.string("Everyday rhythms may have been quieter than the previous stretch.")
            case .happy: return L10n.string("Your mood may have shifted toward quieter or more mixed tones.")
            case .calm: return L10n.string("Things may have felt busier or less settled than before.")
            case .neutral: return L10n.string("Your recent days carried more noticeable emotional shifts.")
            case .sad: return L10n.string("There seems to be a little more breathing room than before.")
            case .anxious: return L10n.string("Things seem to have softened compared with the previous stretch.")
            case .angry: return L10n.string("Your patience seems to have had a little more space lately.")
            case .tired: return L10n.string("Your energy seems to have lifted slightly compared with before.")
            }
        }
    }

    private static func timeHeadline(category: SpectrumMoodCategory, slot: PatternTimeOfDay) -> String {
        switch (category, slot) {
        case (.amazing, .morning): return L10n.string("Mornings tend to feel brightest")
        case (.amazing, .afternoon): return L10n.string("Afternoons tend to feel brightest")
        case (.amazing, .evening): return L10n.string("Evenings tend to feel brightest")
        case (.amazing, .night): return L10n.string("Nights tend to feel brightest")

        case (.happy, .morning): return L10n.string("Mornings often feel lighter")
        case (.happy, .afternoon): return L10n.string("Afternoons often feel lighter")
        case (.happy, .evening): return L10n.string("Evenings often feel lighter")
        case (.happy, .night): return L10n.string("Nights often feel lighter")

        case (.calm, .morning): return L10n.string("Mornings tend to bring more calm")
        case (.calm, .afternoon): return L10n.string("Afternoons tend to bring more calm")
        case (.calm, .evening): return L10n.string("Evenings tend to bring more calm")
        case (.calm, .night): return L10n.string("Nights tend to bring more calm")

        case (.neutral, .morning): return L10n.string("Mornings often feel steady")
        case (.neutral, .afternoon): return L10n.string("Afternoons often feel steady")
        case (.neutral, .evening): return L10n.string("Evenings often feel steady")
        case (.neutral, .night): return L10n.string("Nights often feel steady")

        case (.sad, .morning): return L10n.string("Mornings can feel heavier")
        case (.sad, .afternoon): return L10n.string("Afternoons can feel heavier")
        case (.sad, .evening): return L10n.string("Evenings can feel heavier")
        case (.sad, .night): return L10n.string("Nights can feel heavier")

        case (.anxious, .morning): return L10n.string("Mornings tend to feel more anxious")
        case (.anxious, .afternoon): return L10n.string("Afternoons tend to feel more anxious")
        case (.anxious, .evening): return L10n.string("Evenings tend to feel more anxious")
        case (.anxious, .night): return L10n.string("Nights tend to feel more anxious")

        case (.angry, .morning): return L10n.string("Frustration shows up more in the morning")
        case (.angry, .afternoon): return L10n.string("Frustration shows up more in the afternoon")
        case (.angry, .evening): return L10n.string("Frustration shows up more in the evening")
        case (.angry, .night): return L10n.string("Frustration shows up more at night")

        case (.tired, .morning): return L10n.string("Mornings often feel low on energy")
        case (.tired, .afternoon): return L10n.string("Afternoons often feel low on energy")
        case (.tired, .evening): return L10n.string("Evenings often feel low on energy")
        case (.tired, .night): return L10n.string("Nights often feel low on energy")
        }
    }

    private static func timeObservationFormat(category: SpectrumMoodCategory) -> String {
        switch category {
        case .amazing: return "In %@, about %lld in 10 check-ins felt amazing — more than in %@."
        case .happy: return "In %@, about %lld in 10 check-ins felt happy — more than in %@."
        case .calm: return "In %@, about %lld in 10 check-ins felt calm — more than in %@."
        case .neutral: return "In %@, about %lld in 10 check-ins felt neutral — more than in %@."
        case .sad: return "In %@, about %lld in 10 check-ins felt sad — more than in %@."
        case .anxious: return "In %@, about %lld in 10 check-ins felt anxious — more than in %@."
        case .angry: return "In %@, about %lld in 10 check-ins carried anger — more than in %@."
        case .tired: return "In %@, about %lld in 10 check-ins felt tired — more than in %@."
        }
    }

    private static func timeMeaning(category: SpectrumMoodCategory, slot: PatternTimeOfDay) -> String {
        switch category {
        case .amazing, .happy, .calm:
            return L10n.format("This part of the day seems to give you a natural lift in %@.", slot.localizedInSlotPhrase)
        case .neutral:
            return L10n.string("This part of your day often settles into a quiet, even pace.")
        case .sad, .anxious, .angry, .tired:
            return L10n.string("Noticing when this feeling visits can make it easier to meet it gently.")
        }
    }

    private static func weekdayHeadlineFormat(category: SpectrumMoodCategory) -> String {
        switch category {
        case .amazing: return "%@s tend to feel especially bright"
        case .happy: return "%@s often bring lighter moments"
        case .calm: return "%@s tend to feel calmer"
        case .neutral: return "%@s often feel steady"
        case .sad: return "%@s can feel a little heavier"
        case .anxious: return "%@s tend to feel more tense"
        case .angry: return "%@s carry more frustration"
        case .tired: return "%@s often feel more tiring"
        }
    }

    private static func weekdayObservationFormat(category: SpectrumMoodCategory) -> String {
        switch category {
        case .amazing: return "On %@s, about %lld in 10 check-ins felt amazing compared with other days."
        case .happy: return "On %@s, about %lld in 10 check-ins felt happy compared with other days."
        case .calm: return "On %@s, about %lld in 10 check-ins felt calm compared with other days."
        case .neutral: return "On %@s, about %lld in 10 check-ins felt neutral compared with other days."
        case .sad: return "On %@s, about %lld in 10 check-ins felt sad compared with other days."
        case .anxious: return "On %@s, about %lld in 10 check-ins felt anxious compared with other days."
        case .angry: return "On %@s, about %lld in 10 check-ins carried anger compared with other days."
        case .tired: return "On %@s, about %lld in 10 check-ins felt tired compared with other days."
        }
    }

    private static func weekdayMeaning(category: SpectrumMoodCategory) -> String {
        switch category {
        case .amazing, .happy, .calm:
            return L10n.string("The rhythm of that day seems to support this feeling.")
        case .neutral:
            return L10n.string("That day tends to hold an even, unhurried tone.")
        case .sad, .anxious, .angry, .tired:
            return L10n.string("Knowing this rhythm can help you leave a little extra care for that day.")
        }
    }

    private static func activityHeadlineFormat(category: SpectrumMoodCategory) -> String {
        switch category {
        case .amazing: return "%@ often paired with feeling amazing"
        case .happy: return "%@ often paired with happiness"
        case .calm: return "%@ often went hand in hand with calm"
        case .neutral: return "%@ often paired with a steady mood"
        case .sad: return "%@ showed up alongside sadness"
        case .anxious: return "%@ showed up alongside anxiety"
        case .angry: return "%@ showed up alongside frustration"
        case .tired: return "%@ often paired with feeling tired"
        }
    }

    private static func activityObservationFormat(category: SpectrumMoodCategory) -> String {
        switch category {
        case .amazing: return "When you tagged %@, %lld of %lld check-ins across %lld days felt amazing."
        case .happy: return "When you tagged %@, %lld of %lld check-ins across %lld days felt happy."
        case .calm: return "When you tagged %@, %lld of %lld check-ins across %lld days felt calm."
        case .neutral: return "When you tagged %@, %lld of %lld check-ins across %lld days felt neutral."
        case .sad: return "When you tagged %@, %lld of %lld check-ins across %lld days felt sad."
        case .anxious: return "When you tagged %@, %lld of %lld check-ins across %lld days felt anxious."
        case .angry: return "When you tagged %@, %lld of %lld check-ins across %lld days carried anger."
        case .tired: return "When you tagged %@, %lld of %lld check-ins across %lld days felt tired."
        }
    }

    private static func activityMeaning(category: SpectrumMoodCategory) -> String {
        switch category {
        case .amazing, .happy, .calm:
            return L10n.string("It's a quiet clue about what tends to sit well with you.")
        case .neutral:
            return L10n.string("This activity often appears during grounded, even moments.")
        case .sad, .anxious, .angry, .tired:
            return L10n.string("Noticing this pairing gently helps you see what lingers around it.")
        }
    }

    // MARK: - Reflection Question Pools (Deduplicated across visible insights)

    private static func reflectionPool(for category: SpectrumMoodCategory) -> [String] {
        switch category {
        case .amazing:
            return [
                "What made those bright moments feel so alive?",
                "How could you savor a small piece of that feeling this week?",
                "Who or what was around when things felt that good?"
            ]
        case .happy:
            return [
                "What small detail helped lift your mood in those moments?",
                "Is there a simple ritual from those days you'd like to revisit?",
                "What felt easiest or lightest when you checked in happy?"
            ]
        case .calm:
            return [
                "What helped your mind settle in those quieter moments?",
                "Where in your day does that sense of ease come most naturally?",
                "What would help protect a little more of that stillness?"
            ]
        case .neutral:
            return [
                "What did those steady, in-between moments feel like in your body?",
                "Was there a quiet comfort in having an uneventful stretch?",
                "What gently stands out when you look back at those ordinary days?"
            ]
        case .sad:
            return [
                "What felt heaviest in those moments, and what softened it even slightly?",
                "What kind of comfort or space do you wish you had more of right now?",
                "If a close friend felt this way, what gentle thing would you tell them?"
            ]
        case .anxious:
            return [
                "What seemed to be asking for the most attention in your thoughts?",
                "What usually helps you feel even a little more grounded when tension rises?",
                "Is there one small thing you can set down for today?"
            ]
        case .angry:
            return [
                "What boundary or unmet need might have been underneath that frustration?",
                "What helped you release or cool down after those tense moments?",
                "Looking back, what was the moment right before the frustration peaked?"
            ]
        case .tired:
            return [
                "What has been quietly taking the most out of your energy lately?",
                "What does real rest look like for you when you feel this drained?",
                "Could one small part of your day be made a little lighter?"
            ]
        }
    }

    private static let sharedFallbackReflections: [String] = [
        "What stands out most when you look back at these moments?",
        "What felt most supportive around the time you logged these?",
        "If you could offer yourself one gentle note right now, what would it say?",
        "What small shift would make tomorrow feel a bit kinder?"
    ]

    private static func pickReflection(
        for category: SpectrumMoodCategory,
        seed: UInt64,
        usedKeys: inout Set<String>
    ) -> String {
        let pool = reflectionPool(for: category)
        return selectUnusedKey(from: pool + sharedFallbackReflections, seed: seed, usedKeys: &usedKeys)
    }

    private static func pickVarietyReflection(
        seed: UInt64,
        fallbackCategory: SpectrumMoodCategory,
        usedKeys: inout Set<String>
    ) -> String {
        let varietyPool = [
            "Which of those feelings surprised you most to see side by side?",
            "What helped you move through the shifts between one feeling and the next?",
            "Looking at the whole mix, which mood felt most like home?"
        ]
        return selectUnusedKey(
            from: varietyPool + reflectionPool(for: fallbackCategory) + sharedFallbackReflections,
            seed: seed,
            usedKeys: &usedKeys
        )
    }

    private static func selectUnusedKey(
        from keys: [String],
        seed: UInt64,
        usedKeys: inout Set<String>
    ) -> String {
        guard !keys.isEmpty else { return "" }
        let startIndex = Int(seed % UInt64(keys.count))
        for offset in 0..<keys.count {
            let candidateKey = keys[(startIndex + offset) % keys.count]
            if usedKeys.insert(candidateKey).inserted {
                return L10n.string(String.LocalizationValue(candidateKey))
            }
        }
        return L10n.string(String.LocalizationValue(keys[startIndex]))
    }

    // MARK: - Friendly Evidence Metrics & Date Range

    private static func buildMetrics(for signal: MoodPatternSignal) -> [MoodPatternMetricRow] {
        switch signal.payload {
        case let .periodChange(category, currentCount, currentTotal, currentPct, previousCount, previousTotal, previousPct, _, _):
            return [
                MoodPatternMetricRow(
                    label: L10n.string("This period"),
                    value: L10n.format("%lld of %lld (%lld%%)", currentCount, currentTotal, currentPct),
                    category: category
                ),
                MoodPatternMetricRow(
                    label: L10n.string("Previous period"),
                    value: L10n.format("%lld of %lld (%lld%%)", previousCount, previousTotal, previousPct),
                    category: nil
                )
            ]

        case let .timeOfDay(category, highSlot, lowSlot, highCount, highTotal, highPct, lowCount, lowTotal, lowPct, _):
            return [
                MoodPatternMetricRow(
                    label: highSlot.displayName,
                    value: L10n.format("%lld of %lld (%lld%%)", highCount, highTotal, highPct),
                    category: category
                ),
                MoodPatternMetricRow(
                    label: lowSlot.displayName,
                    value: L10n.format("%lld of %lld (%lld%%)", lowCount, lowTotal, lowPct),
                    category: nil
                )
            ]

        case let .dayOfWeek(category, _, weekdayName, targetCount, targetTotal, targetPct, otherCount, otherTotal, otherPct, _):
            return [
                MoodPatternMetricRow(
                    label: weekdayName,
                    value: L10n.format("%lld of %lld (%lld%%)", targetCount, targetTotal, targetPct),
                    category: category
                ),
                MoodPatternMetricRow(
                    label: L10n.string("Other days"),
                    value: L10n.format("%lld of %lld (%lld%%)", otherCount, otherTotal, otherPct),
                    category: nil
                )
            ]

        case let .emotionalVariety(_, categoryCounts, _, _, _):
            return categoryCounts.map { item in
                MoodPatternMetricRow(
                    label: item.category.displayName,
                    value: item.count == 1 ? L10n.string("1 check-in") : L10n.format("%lld check-ins", item.count),
                    category: item.category
                )
            }

        case let .activityAssociation(tag, category, count, total, pct, _):
            return [
                MoodPatternMetricRow(
                    label: tag.name,
                    value: L10n.format("%lld of %lld (%lld%%)", count, total, pct),
                    category: category
                )
            ]
        }
    }

    private static func formatDateRange(start: Date?, end: Date?) -> String? {
        guard let start, let end else { return nil }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.currentLocale
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        let startStr = formatter.string(from: start)
        let endStr = formatter.string(from: end)
        if startStr == endStr {
            return startStr
        }
        return "\(startStr) – \(endStr)"
    }

    /// Deterministic FNV-1a 64-bit hash so copy selection never changes across SwiftUI redraws or launches.
    private static func stableHash(_ string: String) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return hash
    }
}

private extension PatternTimeOfDay {
    var localizedInSlotPhrase: String {
        switch self {
        case .morning: return L10n.string("the morning")
        case .afternoon: return L10n.string("the afternoon")
        case .evening: return L10n.string("the evening")
        case .night: return L10n.string("the night")
        }
    }
}
