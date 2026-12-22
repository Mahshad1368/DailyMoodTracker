import Foundation

enum OnThisDayAnniversary: Equatable {
    case oneMonth
    case years(Int)

    var isYearly: Bool {
        if case .years = self { return true }
        return false
    }

    var localizedHeadline: String {
        switch self {
        case .oneMonth:
            return L10n.string("One month ago today...")
        case .years(let count):
            if count == 1 {
                return L10n.string("One year ago today...")
            }
            return L10n.format("%lld years ago today...", count)
        }
    }

    var localizedBadge: String {
        switch self {
        case .oneMonth:
            return L10n.string("1 month ago")
        case .years(let count):
            if count == 1 {
                return L10n.string("1 year ago")
            }
            return L10n.format("%lld years ago", count)
        }
    }
}

struct OnThisDayMemory: Identifiable, Equatable {
    let entry: MoodEntry
    let anniversary: OnThisDayAnniversary

    var id: UUID { entry.id }

    static func == (lhs: OnThisDayMemory, rhs: OnThisDayMemory) -> Bool {
        lhs.entry.id == rhs.entry.id && lhs.anniversary == rhs.anniversary
    }
}

enum OnThisDayEngine {
    static let enabledKey = "onThisDayEnabled"
    static let dismissedDateKey = "onThisDayDismissedDate"
    static let hiddenMemoryIDsKey = "onThisDayHiddenMemoryIDs"

    static func memories(
        from allEntries: [MoodEntry],
        referenceDate now: Date = Date(),
        hiddenIDs: Set<UUID>? = nil,
        calendar: Calendar = .current,
        defaults: UserDefaults = .standard
    ) -> [OnThisDayMemory] {
        guard !allEntries.isEmpty else { return [] }

        let resolvedHidden = hiddenIDs ?? hiddenMemoryIDs(defaults: defaults)
        let startOfToday = calendar.startOfDay(for: now)
        let todayMonth = calendar.component(.month, from: startOfToday)
        let todayDay = calendar.component(.day, from: startOfToday)
        let todayYear = calendar.component(.year, from: startOfToday)

        var targetDays: [(date: Date, anniversary: OnThisDayAnniversary)] = []

        // 1+ years ago (exact month & day match; skips non-existent leap day Feb 29 in non-leap years)
        if let earliestYear = allEntries.map({ calendar.component(.year, from: $0.date) }).min(),
           earliestYear < todayYear {
            for yearsAgo in 1...(todayYear - earliestYear) {
                if let candidate = calendar.date(byAdding: .year, value: -yearsAgo, to: startOfToday),
                   calendar.component(.month, from: candidate) == todayMonth,
                   calendar.component(.day, from: candidate) == todayDay {
                    targetDays.append((candidate, .years(yearsAgo)))
                }
            }
        }

        // 1 month ago (exact day match; skips e.g. Mar 31 -> Feb 28/29)
        if let oneMonthCandidate = calendar.date(byAdding: .month, value: -1, to: startOfToday),
           calendar.component(.day, from: oneMonthCandidate) == todayDay {
            targetDays.append((oneMonthCandidate, .oneMonth))
        }

        guard !targetDays.isEmpty else { return [] }

        var seenIDs = Set<UUID>()
        var matches: [OnThisDayMemory] = []

        for entry in allEntries {
            guard !resolvedHidden.contains(entry.id) else { continue }
            guard isEligibleMemory(entry) else { continue }
            guard seenIDs.insert(entry.id).inserted else { continue }

            for target in targetDays {
                if calendar.isDate(entry.date, inSameDayAs: target.date) {
                    matches.append(OnThisDayMemory(entry: entry, anniversary: target.anniversary))
                    break
                }
            }
        }

        return matches.sorted(by: isHigherPriority)
    }

    static func primaryMemory(
        from allEntries: [MoodEntry],
        referenceDate now: Date = Date(),
        hiddenIDs: Set<UUID>? = nil,
        calendar: Calendar = .current,
        defaults: UserDefaults = .standard
    ) -> OnThisDayMemory? {
        memories(
            from: allEntries,
            referenceDate: now,
            hiddenIDs: hiddenIDs,
            calendar: calendar,
            defaults: defaults
        ).first
    }

    static func isEligibleMemory(_ entry: MoodEntry) -> Bool {
        entry.hasPhoto || entry.hasAudio || !WeeklyStoryEngine.personalNoteText(for: entry).isEmpty
    }

    private static func richnessScore(for entry: MoodEntry) -> Int {
        let hasNote = !WeeklyStoryEngine.personalNoteText(for: entry).isEmpty
        if entry.hasPhoto && hasNote { return 4 }
        if entry.hasPhoto { return 3 }
        if entry.hasAudio { return 2 }
        return 1
    }

    private static func isHigherPriority(_ lhs: OnThisDayMemory, _ rhs: OnThisDayMemory) -> Bool {
        if lhs.anniversary.isYearly != rhs.anniversary.isYearly {
            return lhs.anniversary.isYearly
        }
        let lRich = richnessScore(for: lhs.entry)
        let rRich = richnessScore(for: rhs.entry)
        if lRich != rRich {
            return lRich > rRich
        }
        if lRich == 1 {
            let lLen = WeeklyStoryEngine.personalNoteText(for: lhs.entry).count
            let rLen = WeeklyStoryEngine.personalNoteText(for: rhs.entry).count
            if lLen != rLen {
                return lLen > rLen
            }
        }
        if lhs.entry.date != rhs.entry.date {
            return lhs.entry.date > rhs.entry.date
        }
        return lhs.entry.id.uuidString < rhs.entry.id.uuidString
    }

    // MARK: - Preferences & State

    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        if defaults.object(forKey: enabledKey) == nil {
            return true
        }
        return defaults.bool(forKey: enabledKey)
    }

    static func dayStamp(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    static func isDismissedToday(
        referenceDate now: Date = Date(),
        calendar: Calendar = .current,
        defaults: UserDefaults = .standard
    ) -> Bool {
        defaults.string(forKey: dismissedDateKey) == dayStamp(for: now, calendar: calendar)
    }

    static func dismissForToday(
        referenceDate now: Date = Date(),
        calendar: Calendar = .current,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(dayStamp(for: now, calendar: calendar), forKey: dismissedDateKey)
    }

    static func hiddenMemoryIDs(defaults: UserDefaults = .standard) -> Set<UUID> {
        let raw = defaults.stringArray(forKey: hiddenMemoryIDsKey) ?? []
        return Set(raw.compactMap { UUID(uuidString: $0) })
    }

    static func hideMemory(id: UUID, defaults: UserDefaults = .standard) {
        var current = defaults.stringArray(forKey: hiddenMemoryIDsKey) ?? []
        let str = id.uuidString
        if !current.contains(str) {
            current.append(str)
            defaults.set(current, forKey: hiddenMemoryIDsKey)
        }
    }

    static func unhideMemory(id: UUID, defaults: UserDefaults = .standard) {
        var current = defaults.stringArray(forKey: hiddenMemoryIDsKey) ?? []
        current.removeAll { $0 == id.uuidString }
        defaults.set(current, forKey: hiddenMemoryIDsKey)
    }

    static func restoreAllHiddenMemories(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: hiddenMemoryIDsKey)
    }
}
