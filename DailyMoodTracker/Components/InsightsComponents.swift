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
                        .fill((isDark ? Color(hex: "2E3732") : Color.white).opacity(isDark ? 0.65 : 0.76))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(0.28), Color.white.opacity(0.08), Color.white.opacity(0.18)]
                                : [Color.white.opacity(0.92), Color(hex: "D5D0C6").opacity(0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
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

                    Image(systemName: "chevron.forward")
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
                                            Image(systemName: "chevron.forward")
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

// MARK: - Mood Over Time (100% Stacked Bar Chart using Native Swift Charts)
@available(iOS 16.0, *)
struct MoodOverTimeChartCard: View {
    let buckets: [MoodOverTimeBucket]
    let range: AnalyticsDateRange
    let isDark: Bool

    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedBucketIndex: Int? = nil
    @State private var detailBucket: MoodOverTimeBucket? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func color(for category: SpectrumMoodCategory) -> Color {
        if let sm = SpectrumMood(rawValue: category.rawValue) {
            return themeManager.color(for: sm)
        }
        return category.v1MoodType.color
    }

    private var legendItems: [InsightsChartLegendItem] {
        let present = Set(buckets.flatMap { $0.segments.map(\.category) })
        return SpectrumMoodCategory.allCases.compactMap { cat in
            guard present.contains(cat) else { return nil }
            return InsightsChartLegendItem(id: cat.rawValue, label: cat.displayName, color: color(for: cat))
        }
    }

    var body: some View {
        let hasAnyData = buckets.contains { !$0.isEmpty }

        VStack(alignment: .leading, spacing: 12) {
            InsightsSectionHeader(
                title: "Mood Over Time",
                subtitle: "Logged check-ins",
                isDark: isDark
            )

            if !hasAnyData {
                VStack(spacing: 8) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 28))
                        .foregroundColor(theme.textSecondary.opacity(0.45))

                    Text("No logged check-ins in this period")
                        .font(.system(.caption, design: .default))
                        .foregroundColor(theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 140)
            } else {
                Chart {
                    ForEach(Array(buckets.enumerated()), id: \.element.id) { idx, bucket in
                        let xKey = "\(idx)"
                        if bucket.isEmpty {
                            // Empty date / bucket position (explicitly distinct from Neutral)
                            BarMark(
                                x: .value("Bucket", xKey),
                                yStart: .value("Start", 0),
                                yEnd: .value("End", 2.5),
                                width: .ratio(range == .thirtyDays ? 0.62 : 0.56)
                            )
                            .foregroundStyle((isDark ? Color.white : Color.black).opacity(0.08))
                            .cornerRadius(2)
                        } else {
                            ForEach(bucket.segments) { seg in
                                BarMark(
                                    x: .value("Bucket", xKey),
                                    yStart: .value("Start", seg.startPercent),
                                    yEnd: .value("End", seg.endPercent),
                                    width: .ratio(range == .thirtyDays ? 0.62 : 0.56)
                                )
                                .foregroundStyle(color(for: seg.category))
                                .opacity(selectedBucketIndex == nil || selectedBucketIndex == idx ? 1.0 : 0.45)
                            }
                        }
                    }
                }
                .chartYScale(domain: 0...100)
                .chartXAxis {
                    let strideStep: Int = {
                        switch range {
                        case .sevenDays: return 1
                        case .thirtyDays: return 5
                        case .threeMonths: return 2
                        case .oneYear: return 2
                        }
                    }()
                    let axisKeys = stride(from: 0, to: buckets.count, by: strideStep).map { "\($0)" }
                    AxisMarks(values: axisKeys) { value in
                        if let key = value.as(String.self), let idx = Int(key), buckets.indices.contains(idx) {
                            AxisValueLabel {
                                Text(buckets[idx].label)
                                    .font(.system(size: 10))
                                    .foregroundColor(theme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                            .foregroundStyle(theme.textSecondary.opacity(0.22))
                        AxisValueLabel {
                            if let v = value.as(Int.self) {
                                Text("\(v)%")
                                    .font(.system(size: 10))
                                    .foregroundColor(theme.textSecondary)
                            }
                        }
                    }
                }
                .frame(height: 165)
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        Rectangle()
                            .fill(Color.clear)
                            .contentShape(Rectangle())
                            .onTapGesture { location in
                                let origin = geo[proxy.plotAreaFrame].origin
                                let relX = location.x - origin.x
                                if let key: String = proxy.value(atX: relX), let idx = Int(key), buckets.indices.contains(idx) {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        selectedBucketIndex = (selectedBucketIndex == idx) ? nil : idx
                                    }
                                }
                            }
                    }
                }

                // Selected bucket callout (date/period, total check-ins, breakdown, entry access)
                if let idx = selectedBucketIndex, buckets.indices.contains(idx) {
                    let bucket = buckets[idx]
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(bucket.rangeLabel)
                                .font(.system(.caption, design: .serif))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.textPrimary)

                            if bucket.totalCount > 0 && bucket.totalCount <= 2 {
                                Text("Low sample")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(theme.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill((isDark ? Color.white : Color.black).opacity(0.08)))
                            }

                            Spacer()

                            Text("\(bucket.totalCount) \(bucket.totalCount == 1 ? "check-in" : "check-ins")")
                                .font(.system(.caption2, design: .default))
                                .foregroundColor(theme.textSecondary)
                        }

                        if bucket.isEmpty {
                            Text("No check-ins recorded for this period.")
                                .font(.system(.caption2, design: .default))
                                .foregroundColor(theme.textSecondary)
                        } else {
                            HStack(spacing: 10) {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 10) {
                                        ForEach(bucket.segments) { seg in
                                            HStack(spacing: 4) {
                                                MoodEmojiView(emoji: seg.category.emoji, style: .clay, size: 18)
                                                Text("\(seg.count) (\(seg.percentage)%)")
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundColor(theme.textPrimary)
                                                    .fixedSize(horizontal: true, vertical: false)
                                            }
                                        }
                                    }
                                }
                                Button("Entries") {
                                    detailBucket = bucket
                                }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(themeManager.activeAccent(isDark: isDark))
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill((isDark ? Color.white : Color.black).opacity(0.06))
                    )
                }

                // Compact Legend
                if !legendItems.isEmpty {
                    InsightsChartLegend(items: legendItems, isDark: isDark)
                }

                Text("Each column shows the share of logged check-ins, not emotional duration. Tap a column for details.")
                    .font(.system(size: 10, design: .default))
                    .foregroundColor(theme.textSecondary.opacity(0.8))
            }
        }
        .sheet(item: $detailBucket) { bucket in
            MoodBucketEntriesSheet(bucket: bucket, isDark: isDark)
                .environmentObject(dataManager)
        }
    }
}

struct MoodBucketEntriesSheet: View {
    let bucket: MoodOverTimeBucket
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @State private var selectedEntry: MoodEntry? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(bucket.rangeLabel)
                                .font(.system(.title3, design: .serif))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.textPrimary)
                            Text("\(bucket.totalCount) \(bucket.totalCount == 1 ? "check-in" : "check-ins")")
                                .font(.system(.caption, design: .default))
                                .foregroundColor(theme.textSecondary)
                        }

                        if !bucket.segments.isEmpty {
                            InsightsSurfaceCard(isDark: isDark, padding: 12) {
                                VStack(spacing: 8) {
                                    ForEach(bucket.segments) { seg in
                                        HStack(spacing: 10) {
                                            MoodEmojiView(emoji: seg.category.emoji, style: .clay, size: 22)
                                            Text(seg.category.displayName)
                                                .font(.system(.subheadline, design: .default))
                                                .foregroundColor(theme.textPrimary)
                                            Spacer()
                                            Text("\(seg.count) (\(seg.percentage)%)")
                                                .font(.system(.caption, design: .default))
                                                .fontWeight(.semibold)
                                                .foregroundColor(theme.textSecondary)
                                        }
                                    }
                                }
                            }
                        }

                        ForEach(bucket.entries) { entry in
                            Button(action: { selectedEntry = entry }) {
                                InsightsSurfaceCard(isDark: isDark, padding: 12) {
                                    HStack(spacing: 12) {
                                        MoodEmojiView(emoji: entry.displayEmoji, style: .clay, size: 28)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(entry.resolvedMood.displayName)
                                                .font(.system(.subheadline, design: .default))
                                                .fontWeight(.medium)
                                                .foregroundColor(theme.textPrimary)
                                            Text(entry.formattedDateTime)
                                                .font(.system(.caption2, design: .default))
                                                .foregroundColor(theme.textSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.forward")
                                            .font(.caption2.bold())
                                            .foregroundColor(theme.textSecondary.opacity(0.6))
                                    }
                                }
                            }
                            .buttonStyle(.plain)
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
