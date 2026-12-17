//
//  InsightsView.swift
//  DailyMoodTracker
//
//  Complete analytics and insights dashboard with all statistics
//

import SwiftUI
import Charts

struct MilestoneBadgeInfo: Identifiable {
    let id = UUID()
    let emoji: String
    let title: String
    let unlocked: Bool
    let message: String
}

struct InsightsView: View {
    @EnvironmentObject var dataManager: DataManager
    @AppStorage("darkModeEnabled") private var isDarkMode: Bool = true
    @State private var timePeriod: TimePeriod = .week
    @State private var weeklyStory: WeeklyStoryResponse?
    @State private var isLoadingStory = false
    @State private var showingWeeklyStory = false
    @State private var selectedBadge: MilestoneBadgeInfo?

    enum TimePeriod: String, CaseIterable {
        case week = "Week"
        case month = "Month"
        case year = "Year"
    }

    private var theme: ThemeColors {
        isDarkMode ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        ZStack {
            // Dynamic theme background
            DarkThemeBackground(isDark: isDarkMode)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Header
                    Text("Insights")
                        .font(.system(.title2, design: .rounded))
                        .fontWeight(.bold)
                        .foregroundColor(theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                        .padding(.top, 10)

                    // Compact Statistics Overview Cards
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            StatCard(
                                title: "Total Entries",
                                value: "\(dataManager.entries.count)",
                                icon: "calendar",
                                subtitle: "all time",
                                isDark: isDarkMode,
                                accentColor: Color(hex: "00F5D4")
                            )

                            StatCard(
                                title: "Current Streak",
                                value: "\(getCurrentStreak())",
                                icon: "flame.fill",
                                subtitle: getCurrentStreak() == 1 ? "day" : "days",
                                isDark: isDarkMode,
                                accentColor: Color(hex: "F15BB5")
                            )
                        }

                        HStack(spacing: 10) {
                            StatCard(
                                title: "Longest Streak",
                                value: "\(getLongestStreak())",
                                icon: "⭐",
                                subtitle: getLongestStreak() == 1 ? "day" : "days",
                                isDark: isDarkMode,
                                accentColor: Color(hex: "FFB703")
                            )

                            StatCard(
                                title: "This Week",
                                value: "\(getThisWeekCount())",
                                icon: "chart.bar.fill",
                                subtitle: getThisWeekCount() == 1 ? "entry" : "entries",
                                isDark: isDarkMode,
                                accentColor: Color(hex: "9B5DE5")
                            )
                        }

                        // Compact Most Common Mood Strip
                        StatCard(
                            title: "Most Common Mood",
                            value: getMostCommonMoodAllTime().emoji,
                            icon: "star.fill",
                            subtitle: getMostCommonMoodAllTime().name,
                            isWide: true,
                            isDark: isDarkMode
                        )
                    }
                    .padding(.horizontal, 18)

                    // Time Period Toggle
                    HStack(spacing: 0) {
                        ForEach(TimePeriod.allCases, id: \.self) { period in
                            Button(action: { timePeriod = period }) {
                                Text(period.rawValue)
                                    .font(.system(.caption, design: .rounded))
                                    .fontWeight(timePeriod == period ? .semibold : .regular)
                                    .foregroundColor(timePeriod == period ? (isDarkMode ? Color(hex: "0B0B14") : .white) : theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        timePeriod == period ?
                                        theme.accent : Color.clear
                                    )
                                    .cornerRadius(9)
                            }
                        }
                    }
                    .padding(3)
                    .background((isDarkMode ? Color.black : Color.gray).opacity(0.2))
                    .cornerRadius(11)
                    .padding(.horizontal, 18)

                    // Mood Distribution Section
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Mood Distribution")
                                .font(.system(.headline, design: .rounded))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.textPrimary)

                            if getFilteredEntries().isEmpty {
                                VStack(spacing: 8) {
                                    Image(systemName: "chart.pie")
                                        .font(.system(size: 30))
                                        .foregroundColor(theme.textSecondary.opacity(0.5))

                                    Text("No data for this period")
                                        .font(.system(.caption, design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                            } else {
                                VStack(spacing: 10) {
                                    ForEach(MoodType.allCases, id: \.self) { mood in
                                        MoodDistributionBar(
                                            mood: mood,
                                            percentage: calculatePercentage(for: mood),
                                            count: getMoodCount(for: mood),
                                            isDark: isDarkMode
                                        )
                                        .id("\(mood.rawValue)-\(timePeriod.rawValue)")
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // Mood Patterns Chart
                    if #available(iOS 16.0, *) {
                        DarkThemeCard(padding: 14, isDark: isDarkMode) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Mood Patterns")
                                    .font(.system(.headline, design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)

                                MoodPatternsChart(entries: getFilteredEntries())
                                    .frame(height: 150)
                                    .id("chart-\(timePeriod.rawValue)")

                                // Peak happiness insight
                                HStack(spacing: 6) {
                                    Text("☀️")
                                        .font(.system(size: 16))

                                    Text("Peak happiness: \(getPeakHappinessTime())")
                                        .font(.system(.caption, design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                    }

                    // Tag & Activity Correlations Card
                    if !getTagStats().isEmpty {
                        DarkThemeCard(padding: 14, isDark: isDarkMode) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Activity & Mood Impact")
                                    .font(.system(.headline, design: .rounded))
                                    .foregroundColor(theme.textPrimary)

                                ForEach(getTagStats().prefix(5), id: \.tag) { stat in
                                    HStack(spacing: 10) {
                                        Text(stat.tag.icon)
                                            .font(.system(size: 18))
                                        Text(stat.tag.name)
                                            .font(.system(.subheadline, design: .rounded))
                                            .fontWeight(.medium)
                                            .foregroundColor(theme.textPrimary)
                                        Text("(\(stat.count))")
                                            .font(.system(.caption2, design: .rounded))
                                            .foregroundColor(theme.textSecondary)
                                        Spacer()
                                        Text("\(Int(stat.happyPercent))% Happy")
                                            .font(.system(.caption2, design: .rounded))
                                            .fontWeight(.semibold)
                                            .foregroundColor(.green)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Capsule().fill(Color.green.opacity(0.15)))
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                    }

                    // AI Weekly Wrapped Story Card (Clickable -> Launches Interactive Weekly Story!)
                    Button(action: { showingWeeklyStory = true }) {
                        DarkThemeCard(padding: 14, isDark: isDarkMode) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label(weeklyStory?.headline ?? "Your Weekly Reflection", systemImage: "sparkles")
                                        .font(.system(.subheadline, design: .rounded))
                                        .fontWeight(.bold)
                                        .foregroundColor(theme.accent)
                                    Spacer()
                                    Text("Watch ▶")
                                        .font(.system(size: 11, design: .rounded))
                                        .fontWeight(.bold)
                                        .foregroundColor(isDarkMode ? Color(hex: "0B0B14") : .white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(theme.accent))
                                }

                                Text(weeklyStory?.summary ?? "Tap to watch your interactive weekly emoji replay & highlights.")
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundColor(theme.textPrimary)
                                    .multilineTextAlignment(.leading)
                                    .lineSpacing(3)
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // Milestone Badges
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Milestones & Badges")
                                .font(.system(.subheadline, design: .rounded))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.textPrimary)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(milestoneBadges) { badge in
                                        Button(action: {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                                selectedBadge = badge
                                            }
                                        }) {
                                            VStack(spacing: 4) {
                                                Text(badge.emoji)
                                                    .font(.system(size: 24))
                                                    .opacity(badge.unlocked ? 1.0 : 0.28)
                                                Text(badge.title)
                                                    .font(.system(size: 10, design: .rounded))
                                                    .fontWeight(badge.unlocked ? .semibold : .regular)
                                                    .foregroundColor(badge.unlocked ? theme.textPrimary : theme.textSecondary.opacity(0.5))
                                                    .lineLimit(1)
                                            }
                                            .frame(width: 72, height: 62)
                                            .background(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .fill(badge.unlocked ? theme.accent.opacity(0.16) : (isDarkMode ? Color.white : Color.black).opacity(0.04))
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .stroke(badge.unlocked ? theme.accent.opacity(0.45) : Color.clear, lineWidth: 1)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // Insight Card
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        HStack(alignment: .top, spacing: 12) {
                            Text("💡")
                                .font(.system(size: 28))

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Insight of the \(timePeriod.rawValue)")
                                    .font(.system(.subheadline, design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)

                                Text(generateInsight())
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                                    .lineSpacing(3)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.bottom, 20)
            }
        }
        .onAppear {
            timePeriod = .week
            if weeklyStory == nil {
                loadWeeklyStory()
            }
        }
        .overlay {
            if showingWeeklyStory {
                WeeklyStoryView(
                    entries: dataManager.entries,
                    isDark: isDarkMode,
                    onDismiss: { showingWeeklyStory = false },
                    onStartBreathing: { _ in showingWeeklyStory = false }
                )
            } else if let badge = selectedBadge {
                ZStack {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .opacity(0.65)
                        .overlay(Color.black.opacity(isDarkMode ? 0.28 : 0.15))
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                selectedBadge = nil
                            }
                        }

                    VStack(spacing: 14) {
                        Text(badge.emoji)
                            .font(.system(size: 64))
                            .opacity(badge.unlocked ? 1.0 : 0.5)

                        Text(badge.title)
                            .font(.system(.title3, design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(theme.textPrimary)

                        Text(badge.unlocked ? "✅ Unlocked" : "🔒 Locked")
                            .font(.system(.caption, design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(badge.unlocked ? (isDarkMode ? Color(hex: "0B0B14") : .white) : theme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(badge.unlocked ? theme.accent : (isDarkMode ? Color.white : Color.black).opacity(0.1)))

                        Text(badge.message)
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                    .frame(maxWidth: 300)
                    .background(
                        RoundedRectangle(cornerRadius: 24)
                            .fill(isDarkMode ? Color(hex: "16182A").opacity(0.96) : Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 24)
                                    .stroke(theme.accent.opacity(0.45), lineWidth: 1.2)
                            )
                    )
                    .padding(.horizontal, 24)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
    }

    private var milestoneBadges: [MilestoneBadgeInfo] {
        let longest = getLongestStreak()
        let photoCount = dataManager.entries.filter { $0.hasPhoto }.count
        let audioCount = dataManager.entries.filter { $0.hasAudio }.count
        let taggedCount = dataManager.entries.filter { !$0.tags.isEmpty }.count
        return [
            MilestoneBadgeInfo(
                emoji: "🌱",
                title: "First Log",
                unlocked: !dataManager.entries.isEmpty,
                message: dataManager.entries.isEmpty
                    ? "Log your first mood on Home to unlock this badge."
                    : "Unlocked! You've logged \(dataManager.entries.count) total check-ins."
            ),
            MilestoneBadgeInfo(
                emoji: "🔥",
                title: "3-Day Streak",
                unlocked: longest >= 3,
                message: longest >= 3
                    ? "Unlocked! Your longest streak is \(longest) days."
                    : "Log a mood 3 days in a row. Current best: \(longest) / 3 days."
            ),
            MilestoneBadgeInfo(
                emoji: "🏆",
                title: "7-Day Streak",
                unlocked: longest >= 7,
                message: longest >= 7
                    ? "Unlocked! You kept a full 7-day habit streak."
                    : "Log a mood 7 days in a row. Current best: \(longest) / 7 days."
            ),
            MilestoneBadgeInfo(
                emoji: "🌳",
                title: "21-Day Master",
                unlocked: longest >= 21,
                message: longest >= 21
                    ? "Unlocked! You reached the 21-Day Habit Master milestone."
                    : "Log a mood 21 days in a row. Current best: \(longest) / 21 days."
            ),
            MilestoneBadgeInfo(
                emoji: "📷",
                title: "Memory Snap",
                unlocked: photoCount > 0,
                message: photoCount > 0
                    ? "Unlocked! You've saved \(photoCount) photo/GIF memories."
                    : "Attach a photo or GIF to any mood entry to unlock."
            ),
            MilestoneBadgeInfo(
                emoji: "🎤",
                title: "Voice Note",
                unlocked: audioCount > 0,
                message: audioCount > 0
                    ? "Unlocked! You've recorded \(audioCount) voice notes."
                    : "Record a voice note with any mood entry to unlock."
            ),
            MilestoneBadgeInfo(
                emoji: "🏷️",
                title: "Tag Explorer",
                unlocked: taggedCount > 0,
                message: taggedCount > 0
                    ? "Unlocked! You've tagged \(taggedCount) mood entries."
                    : "Add an activity tag (like Work or Exercise) to unlock."
            )
        ]
    }

    private func loadWeeklyStory() {
        isLoadingStory = true
        Task {
            let story = await CloudSyncService.shared.fetchWeeklyStory()
            await MainActor.run {
                self.weeklyStory = story
                self.isLoadingStory = false
            }
        }
    }

    private func getTagStats() -> [(tag: MoodTag, count: Int, happyPercent: Double)] {
        let filtered = getFilteredEntries()
        var results: [(tag: MoodTag, count: Int, happyPercent: Double)] = []
        for tag in MoodTag.allCases {
            let matching = filtered.filter { $0.tags.contains(tag) }
            guard !matching.isEmpty else { continue }
            let happyCount = matching.filter { $0.mood == .happy }.count
            let percent = (Double(happyCount) / Double(matching.count)) * 100.0
            results.append((tag: tag, count: matching.count, happyPercent: percent))
        }
        return results.sorted { $0.happyPercent > $1.happyPercent }
    }

    // MARK: - Streak Calculations

    private func getCurrentStreak() -> Int {
        let calendar = Calendar.current
        var streak = 0
        var checkDate = calendar.startOfDay(for: Date())

        while true {
            let hasEntry = dataManager.entries.contains { entry in
                calendar.isDate(entry.date, inSameDayAs: checkDate)
            }

            if hasEntry {
                streak += 1
                guard let previousDay = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
                checkDate = previousDay
            } else {
                break
            }
        }

        return streak
    }

    private func getLongestStreak() -> Int {
        guard !dataManager.entries.isEmpty else { return 0 }

        let calendar = Calendar.current
        let sortedEntries = dataManager.entries.sorted { $0.date < $1.date }

        var longestStreak = 0
        var currentStreak = 1
        var previousDate = calendar.startOfDay(for: sortedEntries[0].date)

        for i in 1..<sortedEntries.count {
            let currentDate = calendar.startOfDay(for: sortedEntries[i].date)

            if calendar.isDate(currentDate, equalTo: previousDate, toGranularity: .day) {
                // Same day, don't increment
                continue
            } else if let nextDay = calendar.date(byAdding: .day, value: 1, to: previousDate),
                      calendar.isDate(currentDate, equalTo: nextDay, toGranularity: .day) {
                // Consecutive day
                currentStreak += 1
                longestStreak = max(longestStreak, currentStreak)
            } else {
                // Streak broken
                currentStreak = 1
            }

            previousDate = currentDate
        }

        return max(longestStreak, 1)
    }

    private func getThisWeekCount() -> Int {
        let calendar = Calendar.current
        let now = Date()
        guard let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) else {
            return 0
        }

        return dataManager.entries.filter { $0.date >= weekStart }.count
    }

    // MARK: - Helper Functions

    private func getFilteredEntries() -> [MoodEntry] {
        let calendar = Calendar.current
        let now = Date()

        switch timePeriod {
        case .week:
            let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
            return dataManager.entries.filter { $0.date >= weekAgo }
        case .month:
            let monthAgo = calendar.date(byAdding: .month, value: -1, to: now) ?? now
            return dataManager.entries.filter { $0.date >= monthAgo }
        case .year:
            let yearAgo = calendar.date(byAdding: .year, value: -1, to: now) ?? now
            return dataManager.entries.filter { $0.date >= yearAgo }
        }
    }

    private func getMoodCount(for mood: MoodType) -> Int {
        return getFilteredEntries().filter { $0.mood == mood }.count
    }

    private func calculatePercentage(for mood: MoodType) -> Double {
        let entries = getFilteredEntries()
        guard !entries.isEmpty else { return 0 }
        let count = entries.filter { $0.mood == mood }.count
        return Double(count) / Double(entries.count)
    }

    private func getMostCommonMoodAllTime() -> MoodType {
        let entries = dataManager.entries
        guard !entries.isEmpty else { return .neutral }

        let moodCounts = Dictionary(grouping: entries) { $0.mood }
            .mapValues { $0.count }

        return moodCounts.max(by: { $0.value < $1.value })?.key ?? .neutral
    }

    private func getMostCommonMood() -> MoodType {
        let entries = getFilteredEntries()
        guard !entries.isEmpty else { return .neutral }

        let moodCounts = Dictionary(grouping: entries) { $0.mood }
            .mapValues { $0.count }

        return moodCounts.max(by: { $0.value < $1.value })?.key ?? .neutral
    }

    private func getPeakHappinessTime() -> String {
        let happyEntries = getFilteredEntries().filter { $0.mood == .happy }
        guard !happyEntries.isEmpty else { return "N/A" }

        let timeOfDayCounts = Dictionary(grouping: happyEntries) { $0.date.timeOfDay }
            .mapValues { $0.count }

        guard let peak = timeOfDayCounts.max(by: { $0.value < $1.value })?.key else {
            return "N/A"
        }

        switch peak {
        case .morning: return "Mornings"
        case .afternoon: return "Afternoons"
        case .evening: return "Evenings"
        case .night: return "Nights"
        }
    }

    private func generateInsight() -> String {
        let entries = getFilteredEntries()
        guard !entries.isEmpty else {
            return "Start tracking your moods to get personalized insights!"
        }

        let mostCommon = getMostCommonMood()
        let count = getMoodCount(for: mostCommon)
        let currentStreak = getCurrentStreak()

        let insights = [
            "You've been feeling \(mostCommon.name.lowercased()) most often. Keep tracking to discover patterns! 🌟",
            "You logged \(entries.count) moods this \(timePeriod.rawValue.lowercased()). Great job staying mindful! 💪",
            "Your most common mood is \(mostCommon.name). Understanding this is the first step to emotional awareness! 🎯",
            "You felt \(mostCommon.name.lowercased()) \(count) times. What triggers this mood for you? 🤔",
            "Amazing! You're on a \(currentStreak)-day streak! Keep the momentum going! 🔥"
        ]

        return insights.randomElement() ?? insights[0]
    }
}

// MARK: - Stat Card Component
struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    var subtitle: String = ""
    var isWide: Bool = false
    var isDark: Bool = true
    var accentColor: Color? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var effectiveAccent: Color {
        accentColor ?? theme.accent
    }

    var body: some View {
        DarkThemeCard(padding: 12, isDark: isDark) {
            if isWide {
                HStack(spacing: 12) {
                    MoodEmojiView(emoji: value, size: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(theme.textSecondary)
                        Text(subtitle)
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(theme.textPrimary)
                    }

                    Spacer()
                }
            } else {
                HStack(spacing: 10) {
                    if icon.count <= 2 {
                        Text(icon)
                            .font(.system(size: 24))
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 20))
                            .foregroundColor(isDark ? effectiveAccent : theme.accent)
                            .frame(width: 28)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(value)
                                .font(.system(.title3, design: .rounded))
                                .fontWeight(.bold)
                                .foregroundColor(theme.textPrimary)
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.system(.caption2, design: .rounded))
                                    .foregroundColor(theme.textSecondary.opacity(0.75))
                            }
                        }

                        Text(title)
                            .font(.system(.caption2, design: .rounded))
                            .foregroundColor(theme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .fill(
                    RadialGradient(
                        colors: isDark && accentColor != nil
                            ? [effectiveAccent.opacity(0.16), Color.clear]
                            : [Color.clear],
                        center: .top,
                        startRadius: 4,
                        endRadius: 90
                    )
                )
                .allowsHitTesting(false)
        )
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Mood Distribution Bar
struct MoodDistributionBar: View {
    let mood: MoodType
    let percentage: Double
    let count: Int
    var isDark: Bool = true

    @State private var animatedPercentage: Double = 0

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                MoodEmojiView(emoji: mood.emoji, size: 22)

                Text(mood.name)
                    .font(.system(.caption, design: .rounded))
                    .fontWeight(.medium)
                    .foregroundColor(theme.textPrimary)
                    .frame(width: 60, alignment: .leading)

                Spacer()

                Text("\(count)")
                    .font(.system(.caption2, design: .rounded))
                    .foregroundColor(theme.textSecondary)

                Text("\(Int(percentage * 100))%")
                    .font(.system(.caption, design: .rounded))
                    .fontWeight(.semibold)
                    .foregroundColor(theme.textPrimary)
                    .frame(width: 40, alignment: .trailing)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Background bar
                    RoundedRectangle(cornerRadius: 6)
                        .fill((isDark ? Color.white : Color.gray).opacity(0.1))
                        .frame(height: 8)

                    // Filled bar with gradient
                    RoundedRectangle(cornerRadius: 6)
                        .fill(
                            LinearGradient(
                                colors: mood.gradientColors,
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geometry.size.width * animatedPercentage, height: 8)
                }
            }
            .frame(height: 12)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.0)) {
                animatedPercentage = percentage
            }
        }
        .onChange(of: percentage) { newPercentage in
            withAnimation(.easeInOut(duration: 0.6)) {
                animatedPercentage = newPercentage
            }
        }
    }
}

// MARK: - Mood Patterns Chart
@available(iOS 16.0, *)
struct MoodPatternsChart: View {
    let entries: [MoodEntry]

    var body: some View {
        if entries.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 40))
                    .foregroundColor(.white.opacity(0.3))

                Text("Not enough data")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
        } else {
            Chart {
                ForEach(aggregatedData(), id: \.date) { data in
                    LineMark(
                        x: .value("Date", data.date),
                        y: .value("Score", data.averageScore)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: "667EEA"), Color(hex: "764BA2")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 3))

                    AreaMark(
                        x: .value("Date", data.date),
                        y: .value("Score", data.averageScore)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: "667EEA").opacity(0.3), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic) { _ in
                    AxisValueLabel()
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic) { _ in
                    AxisValueLabel()
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
    }

    private func aggregatedData() -> [MoodDataPoint] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { entry in
            calendar.startOfDay(for: entry.date)
        }

        return grouped.map { date, entries in
            let scores = entries.map { moodScore(for: $0.mood) }
            let average = scores.reduce(0, +) / Double(scores.count)
            return MoodDataPoint(date: date, averageScore: average)
        }
        .sorted { $0.date < $1.date }
    }

    private func moodScore(for mood: MoodType) -> Double {
        switch mood {
        case .happy: return 5.0
        case .neutral: return 3.0
        case .sad: return 2.0
        case .angry: return 1.5
        case .sleepy: return 2.5
        }
    }
}

struct MoodDataPoint {
    let date: Date
    let averageScore: Double
}

#Preview {
    InsightsView()
        .environmentObject(DataManager())
}
