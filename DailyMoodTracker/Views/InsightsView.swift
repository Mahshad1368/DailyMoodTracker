//
//  InsightsView.swift
//  DailyMoodTracker
//
//  Modular Quiet Luxury analytics experience (Task 05 UI Foundation)
//

import SwiftUI
import Charts

struct InsightsView: View {
    @EnvironmentObject var dataManager: DataManager
    @AppStorage("darkModeEnabled") private var isDarkMode: Bool = true
    @ObservedObject private var themeManager = MoodThemeManager.shared

    @State private var selectedRange: AnalyticsDateRange = {
        if CommandLine.arguments.contains("-insightsRange30D") { return .thirtyDays }
        if CommandLine.arguments.contains("-insightsRange3M") { return .threeMonths }
        if CommandLine.arguments.contains("-insightsRange1Y") { return .oneYear }
        return .sevenDays
    }()
    @State private var selectedCategoryStat: MoodOverviewCategoryStat? = nil
    @State private var weeklyStory: WeeklyStoryResponse?
    @State private var isLoadingStory = false
    @State private var showingWeeklyStory = false

    private var theme: ThemeColors {
        isDarkMode ? Color.darkTheme : Color.lightTheme
    }

    private var periodDataset: AnalyticsPeriodDataset {
        AnalyticsPeriodDataset.build(from: dataManager.entries, range: selectedRange)
    }

    var body: some View {
        let dataset = periodDataset
        let activeAccent = themeManager.activeAccent(isDark: isDarkMode)

        ZStack {
            // Global Dynamic Mood Theme background
            DarkThemeBackground(isDark: isDarkMode)

            ScrollViewReader { scrollProxy in
                ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 18, pinnedViews: [.sectionHeaders]) {
                    // 1. Insights Header
                    Text("Insights")
                        .font(.system(.largeTitle, design: .serif))
                        .fontWeight(.semibold)
                        .foregroundColor(theme.textPrimary)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)

                    // 2 & 3. Sticky Shared Date Range Selector + Selected Date Interval
                    Section {
                        VStack(spacing: 18) {
                            if dataManager.entries.isEmpty {
                                InsightsEmptyStateView(isDark: isDarkMode)
                            } else {
                                // 4. Mood Overview
                                let overview = dataset.moodOverview()
                                InsightsSurfaceCard(isDark: isDarkMode) {
                                    VStack(alignment: .leading, spacing: 14) {
                                        InsightsSectionHeader(
                                            title: "Mood Overview",
                                            subtitle: "\(overview.totalCheckIns) \(overview.totalCheckIns == 1 ? "check-in" : "check-ins") · \(overview.daysLogged) \(overview.daysLogged == 1 ? "day" : "days") logged",
                                            isDark: isDarkMode
                                        )

                                        if overview.categories.isEmpty {
                                            InsightsEmptyStateView(
                                                isDark: isDarkMode,
                                                message: "No entries in this date range yet."
                                            )
                                        } else {
                                            VStack(spacing: 12) {
                                                ForEach(overview.categories) { stat in
                                                    MoodOverviewCategoryBar(
                                                        stat: stat,
                                                        isDark: isDarkMode,
                                                        onTap: {
                                                            selectedCategoryStat = stat
                                                        }
                                                    )
                                                    .id("\(stat.category.rawValue)-\(selectedRange.rawValue)")
                                                }
                                            }
                                        }
                                    }
                                }

                                // 5. Mood Over Time (100% Stacked Bar Chart)
                                if #available(iOS 16.0, *) {
                                    InsightsSurfaceCard(isDark: isDarkMode) {
                                        MoodOverTimeChartCard(
                                            buckets: dataset.moodOverTimeBuckets(),
                                            range: selectedRange,
                                            isDark: isDarkMode
                                        )
                                        .environmentObject(dataManager)
                                        .id("mood-over-time-\(selectedRange.rawValue)")
                                    }
                                }

                                // 6. Mood Connections
                                InsightsSurfaceCard(isDark: isDarkMode) {
                                    MoodConnectionsCard(
                                        connections: dataset.moodConnections(),
                                        isDark: isDarkMode
                                    )
                                    .environmentObject(dataManager)
                                }
                                .id("mood-connections")

                                // 7. Your Patterns
                                InsightsSurfaceCard(isDark: isDarkMode) {
                                    VStack(alignment: .leading, spacing: 10) {
                                        InsightsSectionHeader(
                                            title: "Your Patterns",
                                            subtitle: selectedRange.localizedTitle,
                                            isDark: isDarkMode
                                        )

                                        HStack(spacing: 12) {
                                            MoodEmojiView(emoji: "☀️", style: .native, size: 24)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Peak Positive Time")
                                                    .font(.system(.caption, design: .default))
                                                    .foregroundColor(theme.textSecondary)
                                                Text(peakHappinessLabel(for: dataset))
                                                    .font(.system(.subheadline, design: .serif))
                                                    .fontWeight(.medium)
                                                    .foregroundColor(theme.textPrimary)
                                            }
                                            Spacer()
                                        }
                                    }
                                }
                            }

                            // 8. Weekly Stories Access
                            Button(action: { showingWeeklyStory = true }) {
                                InsightsSurfaceCard(isDark: isDarkMode) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Label(weeklyStory?.headline ?? "Weekly Stories", systemImage: "sparkles")
                                                .font(.system(.subheadline, design: .serif))
                                                .fontWeight(.semibold)
                                                .foregroundColor(activeAccent)
                                            Spacer()
                                            Text("Watch")
                                                .font(.system(.caption, design: .default))
                                                .fontWeight(.semibold)
                                                .foregroundColor(activeAccent.accessibleForeground)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 5)
                                                .background(Capsule().fill(activeAccent))
                                        }

                                        Text(weeklyStory?.summary ?? "Tap to watch your interactive weekly mood replay.")
                                            .font(.system(.caption, design: .default))
                                            .foregroundColor(theme.textSecondary)
                                            .multilineTextAlignment(.leading)
                                            .lineSpacing(3)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                    } header: {
                        InsightsDateRangeBar(
                            selectedRange: $selectedRange,
                            formattedInterval: selectedRange.formattedInterval(),
                            entryCount: dataset.entryCount,
                            daysLogged: dataset.daysLogged,
                            previousEntryCount: dataset.previousEntryCount,
                            entryCountDelta: dataset.entryCountDelta,
                            isDark: isDarkMode
                        )
                    }
                }
                .onAppear {
                    if CommandLine.arguments.contains("-scrollToMoodConnections") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            withAnimation {
                                scrollProxy.scrollTo("mood-connections", anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        }
        .onAppear {
            if weeklyStory == nil {
                loadWeeklyStory()
            }
        }
        .sheet(item: $selectedCategoryStat) { stat in
            MoodCategoryEntriesSheet(
                stat: stat,
                entries: dataset.entries(for: stat.category),
                dateInterval: selectedRange.formattedInterval(),
                isDark: isDarkMode
            )
            .environmentObject(dataManager)
        }
        .overlay {
            if showingWeeklyStory {
                WeeklyStoryView(
                    entries: dataManager.entries,
                    isDark: isDarkMode,
                    onDismiss: { showingWeeklyStory = false },
                    onStartBreathing: { _ in showingWeeklyStory = false }
                )
            }
        }
    }

    private func loadWeeklyStory() {
        guard !isLoadingStory else { return }
        isLoadingStory = true
        Task {
            let story = await CloudSyncService.shared.fetchWeeklyStory()
            await MainActor.run {
                self.weeklyStory = story
                self.isLoadingStory = false
            }
        }
    }

    private func peakHappinessLabel(for dataset: AnalyticsPeriodDataset) -> String {
        guard let peak = dataset.peakHappinessTimeOfDay() else { return "Not enough data yet" }
        switch peak {
        case .morning: return "Mornings"
        case .afternoon: return "Afternoons"
        case .evening: return "Evenings"
        case .night: return "Nights"
        }
    }
}

#Preview {
    InsightsView()
        .environmentObject(DataManager())
}
