//
//  InsightsComponents.swift
//  DailyMoodTracker
//
//  Modular, reusable Quiet Luxury UI components for Insights
//

import SwiftUI
import Charts

// MARK: - Section Header
struct InsightsSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    let isDark: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(LocalizedStringKey(title))
                .font(.system(.headline, design: .serif))
                .fontWeight(.semibold)
                .foregroundColor(theme.textPrimary)

            Spacer()

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(.caption, design: .default))
                    .foregroundColor(theme.textSecondary)
            }
        }
    }
}

// MARK: - Clean Matte Surface Container
struct InsightsSurfaceCard<Content: View>: View {
    let isDark: Bool
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 16)
                        .fill((isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9")).opacity(0.68))
                }
            )
    }
}

// MARK: - Sticky Date Range Selector + Interval Bar
struct InsightsDateRangeBar: View {
    @Binding var selectedRange: AnalyticsDateRange
    let formattedInterval: String
    let entryCount: Int
    let daysLogged: Int
    let previousEntryCount: Int
    let entryCountDelta: Int
    let isDark: Bool

    @ObservedObject private var themeManager = MoodThemeManager.shared

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        let accent = themeManager.activeAccent(isDark: isDark)

        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(AnalyticsDateRange.allCases) { range in
                    let isSelected = selectedRange == range
                    Button(action: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.22)) {
                            selectedRange = range
                        }
                    }) {
                        Text(range.shortLabel)
                            .font(.system(.caption, design: .default))
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundColor(isSelected ? accent.accessibleForeground : theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(isSelected ? accent : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill((isDark ? Color(hex: "242B27") : Color(hex: "EDE9E1")).opacity(0.85))
            )

            HStack {
                Text(formattedInterval)
                    .font(.system(.caption2, design: .default))
                    .foregroundColor(theme.textSecondary)

                Spacer()

                if entryCount > 0 || previousEntryCount > 0 {
                    Text("\(entryCount) \(entryCount == 1 ? "entry" : "entries") • \(daysLogged)d")
                        .font(.system(.caption2, design: .default))
                        .foregroundColor(theme.textSecondary)

                    if previousEntryCount > 0 {
                        Text(entryCountDelta >= 0 ? "(+\(entryCountDelta))" : "(\(entryCountDelta))")
                            .font(.system(.caption2, design: .default))
                            .fontWeight(.medium)
                            .foregroundColor(entryCountDelta >= 0 ? accent : theme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(
            themeManager.activeBackgroundColor(isDark: isDark).opacity(0.94)
        )
    }
}

// MARK: - Empty State
struct InsightsEmptyStateView: View {
    let isDark: Bool
    var message: String = "Your insights will grow as you check in."

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        InsightsSurfaceCard(isDark: isDark, padding: 24) {
            VStack(spacing: 12) {
                MoodEmojiView(emoji: "🌱", style: .clay, size: 52)
                Text(LocalizedStringKey(message))
                    .font(.system(.subheadline, design: .serif))
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Chart Legend
struct InsightsChartLegendItem: Identifiable {
    let id: String
    let label: String
    let color: Color
}

struct InsightsChartLegend: View {
    let items: [InsightsChartLegendItem]
    let isDark: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(items) { item in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 8, height: 8)
                        Text(item.label)
                            .font(.system(.caption2, design: .default))
                            .foregroundColor(theme.textSecondary)
                    }
                }
            }
        }
    }
}

// MARK: - Mood Overview Category Bar (8 Spectrum Categories, Muted Colors)
struct MoodOverviewCategoryBar: View {
    let stat: MoodOverviewCategoryStat
    var isDark: Bool = true
    var onTap: () -> Void

    @State private var animatedRatio: Double = 0
    @ObservedObject private var themeManager = MoodThemeManager.shared

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var barColor: Color {
        if let sm = SpectrumMood(rawValue: stat.category.rawValue) {
            return themeManager.color(for: sm)
        }
        return stat.category.v1MoodType.color
    }

    var body: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTap()
        }) {
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    MoodEmojiView(emoji: stat.category.emoji, style: .clay, size: 26)

                    Text(LocalizedStringKey(stat.category.displayName))
                        .font(.system(.subheadline, design: .default))
                        .fontWeight(.medium)
                        .foregroundColor(theme.textPrimary)

                    Spacer()

                    Text("\(stat.count)")
                        .font(.system(.caption, design: .default))
                        .foregroundColor(theme.textSecondary)

                    Text("\(stat.percentage)%")
                        .font(.system(.caption, design: .default))
                        .fontWeight(.semibold)
                        .foregroundColor(theme.textPrimary)
                        .frame(width: 40, alignment: .trailing)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(theme.textSecondary.opacity(0.6))
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill((isDark ? Color.white : Color.black).opacity(0.08))
                            .frame(height: 7)

                        RoundedRectangle(cornerRadius: 5)
                            .fill(barColor)
                            .frame(width: max(0, geometry.size.width * animatedRatio), height: 7)
                    }
                }
                .frame(height: 10)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.65)) {
                animatedRatio = Double(stat.percentage) / 100.0
            }
        }
        .onChange(of: stat.percentage) { newValue in
            withAnimation(.easeInOut(duration: 0.4)) {
                animatedRatio = Double(newValue) / 100.0
            }
        }
    }
}

// MARK: - Filtered Category Detail Sheet (Contributors + Filtered Entries)
struct MoodCategoryEntriesSheet: View {
    let stat: MoodOverviewCategoryStat
    let entries: [MoodEntry]
    let dateInterval: String
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedEntry: MoodEntry? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var categoryColor: Color {
        if let sm = SpectrumMood(rawValue: stat.category.rawValue) {
            return themeManager.color(for: sm)
        }
        return stat.category.v1MoodType.color
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // Category Summary Header
                        HStack(spacing: 14) {
                            MoodEmojiView(emoji: stat.category.emoji, style: .clay, size: 46)

                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(stat.category.displayName) — \(stat.count) \(stat.count == 1 ? "entry" : "entries")")
                                    .font(.system(.title3, design: .serif))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)

                                Text(dateInterval)
                                    .font(.system(.caption, design: .default))
                                    .foregroundColor(theme.textSecondary)
                            }
                            Spacer()
                        }

                        // Contributing Emojis Breakdown
                        if !stat.contributors.isEmpty {
                            InsightsSurfaceCard(isDark: isDark, padding: 14) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Included Moods")
                                        .font(.system(.caption, design: .serif))
                                        .fontWeight(.semibold)
                                        .foregroundColor(theme.textSecondary)

                                    ForEach(stat.contributors) { item in
                                        HStack(spacing: 10) {
                                            MoodEmojiView(emoji: item.emoji, style: .clay, size: 22)
                                            Text(item.name)
                                                .font(.system(.subheadline, design: .default))
                                                .foregroundColor(theme.textPrimary)
                                            Spacer()
                                            Text("\(item.count)")
                                                .font(.system(.subheadline, design: .default))
                                                .fontWeight(.semibold)
                                                .foregroundColor(categoryColor)
                                        }
                                    }
                                }
                            }
                        }

                        // Filtered Entries List
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Entries")
                                .font(.system(.caption, design: .serif))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.textSecondary)

                            ForEach(entries) { entry in
                                Button(action: { selectedEntry = entry }) {
                                    InsightsSurfaceCard(isDark: isDark, padding: 12) {
                                        HStack(spacing: 12) {
                                            MoodEmojiView(emoji: entry.displayEmoji, style: .clay, size: 30)

                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(spacing: 6) {
                                                    Text(entry.resolvedMood.displayName)
                                                        .font(.system(.subheadline, design: .default))
                                                        .fontWeight(.medium)
                                                        .foregroundColor(theme.textPrimary)
                                                    Text("· \(entry.formattedDateTime)")
                                                        .font(.system(.caption2, design: .default))
                                                        .foregroundColor(theme.textSecondary)
                                                }

                                                if !entry.note.isEmpty {
                                                    Text(entry.note)
                                                        .font(.system(.caption, design: .default))
                                                        .foregroundColor(theme.textSecondary)
                                                        .lineLimit(2)
                                                }
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption2.bold())
                                                .foregroundColor(theme.textSecondary.opacity(0.6))
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $selectedEntry) { entry in
                EntryDetailSheet(entry: entry, isDark: isDark) {
                    dataManager.deleteEntry(entry)
                }
                    .environmentObject(dataManager)
            }
        }
    }
}

// MARK: - Mood Distribution Bar (Muted Spectrum Colors)
struct MoodDistributionBar: View {
    let mood: MoodType
    let percentage: Double
    let count: Int
    var isDark: Bool = true

    @State private var animatedPercentage: Double = 0
    @ObservedObject private var themeManager = MoodThemeManager.shared

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var barColor: Color {
        let cat = SpectrumMoodCategory.fromLegacyV1(mood)
        if let sm = SpectrumMood(rawValue: cat.rawValue) {
            return themeManager.color(for: sm)
        }
        return mood.color
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                MoodEmojiView(emoji: mood.emoji, style: .clay, size: 24)

                Text(mood.name)
                    .font(.system(.caption, design: .default))
                    .fontWeight(.medium)
                    .foregroundColor(theme.textPrimary)
                    .frame(width: 60, alignment: .leading)

                Spacer()

                Text("\(count)")
                    .font(.system(.caption2, design: .default))
                    .foregroundColor(theme.textSecondary)

                Text("\(Int(percentage * 100))%")
                    .font(.system(.caption, design: .default))
                    .fontWeight(.semibold)
                    .foregroundColor(theme.textPrimary)
                    .frame(width: 38, alignment: .trailing)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill((isDark ? Color.white : Color.black).opacity(0.08))
                        .frame(height: 7)

                    RoundedRectangle(cornerRadius: 5)
                        .fill(barColor)
                        .frame(width: max(0, geometry.size.width * animatedPercentage), height: 7)
                }
            }
            .frame(height: 10)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.75)) {
                animatedPercentage = percentage
            }
        }
        .onChange(of: percentage) { newPercentage in
            withAnimation(.easeInOut(duration: 0.45)) {
                animatedPercentage = newPercentage
            }
        }
    }
}

// MARK: - Mood Patterns Chart (Light & Dark Adaptive, Muted Palette)
@available(iOS 16.0, *)
struct MoodPatternsChart: View {
    let entries: [MoodEntry]
    var isDark: Bool = true

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private let lineColor = Color(hex: "8EAD9C") // Muted Eucalyptus

    var body: some View {
        if entries.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 30))
                    .foregroundColor(theme.textSecondary.opacity(0.45))

                Text("Not enough data for this period")
                    .font(.system(.caption, design: .default))
                    .foregroundColor(theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 140)
        } else {
            Chart {
                ForEach(aggregatedData(), id: \.date) { data in
                    LineMark(
                        x: .value("Date", data.date),
                        y: .value("Score", data.averageScore)
                    )
                    .foregroundStyle(lineColor)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))

                    AreaMark(
                        x: .value("Date", data.date),
                        y: .value("Score", data.averageScore)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [lineColor.opacity(0.24), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .chartYScale(domain: 1...5)
            .chartXAxis {
                AxisMarks(values: .automatic) { _ in
                    AxisValueLabel()
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic) { _ in
                    AxisValueLabel()
                        .foregroundStyle(theme.textSecondary)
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
            let scores = entries.map { Double($0.resolvedMood.positivityScore) }
            let average = scores.reduce(0, +) / Double(scores.count)
            return MoodDataPoint(date: date, averageScore: average)
        }
        .sorted { $0.date < $1.date }
    }
}

struct MoodDataPoint {
    let date: Date
    let averageScore: Double
}
