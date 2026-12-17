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
    @State private var showingWeeklyStoriesArchive = false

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
                                let connections = dataset.moodConnections()
                                InsightsSurfaceCard(isDark: isDarkMode) {
                                    MoodConnectionsCard(
                                        connections: connections,
                                        isDark: isDarkMode
                                    )
                                    .environmentObject(dataManager)
                                }
                                .id("mood-connections")

                                // 7. Your Patterns
                                let topConnectionTags = Set(connections.prefix(3).map(\.tag))
                                InsightsSurfaceCard(isDark: isDarkMode) {
                                    MoodPatternsCard(
                                        patterns: dataset.patterns(excludedTags: topConnectionTags),
                                        rangeTitle: selectedRange.localizedTitle,
                                        isDark: isDarkMode
                                    )
                                    .environmentObject(dataManager)
                                }
                                .id("your-patterns")
                            }

                            // 8. Your Weekly Story Access
                            let localWeeklyReport = WeeklyStoryEngine.build(allEntries: dataManager.entries)
                            let validatedServerStory = WeeklyStoryEngine.validateBackendSummary(weeklyStory, against: localWeeklyReport)
                            Button(action: { showingWeeklyStory = true }) {
                                InsightsSurfaceCard(isDark: isDarkMode) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Label("Your Weekly Story", systemImage: "sparkles")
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

                                        Text(validatedServerStory?.summary ?? localWeeklyReport.summarySubtitle)
                                            .font(.system(.caption, design: .default))
                                            .foregroundColor(theme.textSecondary)
                                            .multilineTextAlignment(.leading)
                                            .lineSpacing(3)
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            // 9. Weekly Stories Archive Row
                            Button(action: { showingWeeklyStoriesArchive = true }) {
                                InsightsSurfaceCard(isDark: isDarkMode, padding: 14) {
                                    HStack(spacing: 12) {
                                        Image(systemName: "archivebox")
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(activeAccent)
                                        Text("Weekly Stories")
                                            .font(.system(.subheadline, design: .serif))
                                            .fontWeight(.medium)
                                            .foregroundColor(theme.textPrimary)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption2.bold())
                                            .foregroundColor(theme.textSecondary.opacity(0.6))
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
                    } else if CommandLine.arguments.contains("-scrollToPatterns") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            withAnimation {
                                scrollProxy.scrollTo("your-patterns", anchor: .center)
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
            if CommandLine.arguments.contains("-openWeeklyStory") {
                showingWeeklyStory = true
            } else if CommandLine.arguments.contains("-openWeeklyArchive") {
                showingWeeklyStoriesArchive = true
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
        .sheet(isPresented: $showingWeeklyStoriesArchive) {
            WeeklyStoriesArchiveView(isDark: isDarkMode)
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
}

#Preview {
    InsightsView()
        .environmentObject(DataManager())
}
