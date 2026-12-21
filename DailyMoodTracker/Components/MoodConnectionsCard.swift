import SwiftUI

struct MoodConnectionsCard: View {
    let connections: [MoodConnectionSummary]
    let isDark: Bool

    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedConnection: MoodConnectionSummary? = nil
    @State private var showAllSheet = false

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                InsightsSectionHeader(
                    title: "Mood Connections",
                    subtitle: connections.isEmpty ? nil : "\(connections.count) \(connections.count == 1 ? "activity" : "activities")",
                    isDark: isDark
                )

                if connections.count > 3 {
                    Button(action: { showAllSheet = true }) {
                        Text("See all")
                            .font(.system(.caption, design: .default))
                            .fontWeight(.semibold)
                            .foregroundColor(themeManager.activeAccent(isDark: isDark))
                    }
                    .buttonStyle(.plain)
                }
            }

            if connections.isEmpty {
                Text("Log activities with your moods to discover connections.")
                    .font(.system(.caption, design: .default))
                    .foregroundColor(theme.textSecondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(connections.prefix(3)) { connection in
                        Button(action: { selectedConnection = connection }) {
                            MoodConnectionRow(connection: connection, isDark: isDark)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .sheet(item: $selectedConnection) { connection in
            MoodConnectionDetailSheet(connection: connection, isDark: isDark)
                .environmentObject(dataManager)
        }
        .sheet(isPresented: $showAllSheet) {
            AllMoodConnectionsSheet(connections: connections, isDark: isDark)
                .environmentObject(dataManager)
        }
    }
}

struct MoodConnectionRow: View {
    let connection: MoodConnectionSummary
    let isDark: Bool

    @ObservedObject private var themeManager = MoodThemeManager.shared

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func categoryColor(_ category: SpectrumMoodCategory) -> Color {
        if let sm = SpectrumMood(rawValue: category.rawValue) {
            return themeManager.color(for: sm)
        }
        return category.v1MoodType.color
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(connection.tag.icon)
                .font(.system(size: 20))

            VStack(alignment: .leading, spacing: 2) {
                Text(connection.tag.name)
                    .font(.system(.subheadline, design: .default))
                    .fontWeight(.medium)
                    .foregroundColor(theme.textPrimary)

                Text(connection.entryCountText)
                    .font(.system(.caption2, design: .default))
                    .foregroundColor(theme.textSecondary)
            }

            Spacer()

            if let primary = connection.primaryCategory,
               let label = connection.dominantDisplayText {
                let badgeColor = categoryColor(primary)
                HStack(spacing: 5) {
                    MoodEmojiView(emoji: primary.emoji, style: .clay, size: 16)
                    Text(label)
                        .font(.system(.caption2, design: .default))
                        .fontWeight(.semibold)
                        .foregroundColor(badgeColor.accessibleForeground)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(badgeColor.opacity(0.9)))
            }

            Image(systemName: "chevron.forward")
                .font(.caption2.bold())
                .foregroundColor(theme.textSecondary.opacity(0.55))
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct AllMoodConnectionsSheet: View {
    let connections: [MoodConnectionSummary]
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedConnection: MoodConnectionSummary? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        ForEach(connections) { connection in
                            Button(action: { selectedConnection = connection }) {
                                InsightsSurfaceCard(isDark: isDark, padding: 14) {
                                    MoodConnectionRow(connection: connection, isDark: isDark)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Mood Connections")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(themeManager.activeAccent(isDark: isDark))
                }
            }
            .sheet(item: $selectedConnection) { connection in
                MoodConnectionDetailSheet(connection: connection, isDark: isDark)
                    .environmentObject(dataManager)
            }
        }
    }
}

struct MoodConnectionDetailSheet: View {
    let connection: MoodConnectionSummary
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedEntry: MoodEntry? = nil
    @State private var showAllEntries = false

    private var deduplicatedEntries: [MoodEntry] {
        var seen = Set<String>()
        return connection.associatedEntries.filter { entry in
            let key = "\(Int(entry.date.timeIntervalSince1970 / 60))_\(entry.displayEmoji)_\(entry.resolvedMood.spectrumCategory.rawValue)"
            return seen.insert(key).inserted
        }
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func categoryColor(_ category: SpectrumMoodCategory) -> Color {
        if let sm = SpectrumMood(rawValue: category.rawValue) {
            return themeManager.color(for: sm)
        }
        return category.v1MoodType.color
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Header summary
                        HStack(spacing: 12) {
                            Text(connection.tag.icon)
                                .font(.system(size: 32))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(connection.tag.name)
                                    .font(.system(.title3, design: .serif))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)
                                Text("\(connection.entryCountText) across \(connection.distinctDaysText)")
                                    .font(.system(.caption, design: .default))
                                    .foregroundColor(theme.textSecondary)
                            }
                        }

                        // Descriptive observation
                        InsightsSurfaceCard(isDark: isDark, padding: 14) {
                            Text(connection.descriptiveSummaryText)
                                .font(.system(.subheadline, design: .default))
                                .foregroundColor(theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        // Mood distribution
                        InsightsSurfaceCard(isDark: isDark, padding: 14) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Mood Distribution")
                                    .font(.system(.subheadline, design: .serif))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)

                                ForEach(connection.distribution) { stat in
                                    let barColor = categoryColor(stat.category)
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 8) {
                                            MoodEmojiView(emoji: stat.category.emoji, style: .clay, size: 22)
                                            Text(stat.category.displayName)
                                                .font(.system(.subheadline, design: .default))
                                                .fontWeight(.medium)
                                                .foregroundColor(theme.textPrimary)
                                            Spacer()
                                            Text("\(stat.count) (\(stat.percentage)%)")
                                                .font(.system(.caption, design: .default))
                                                .fontWeight(.semibold)
                                                .foregroundColor(theme.textSecondary)
                                        }

                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                RoundedRectangle(cornerRadius: 4)
                                                    .fill(theme.textPrimary.opacity(0.08))
                                                RoundedRectangle(cornerRadius: 4)
                                                    .fill(barColor)
                                                    .frame(width: max(6, geo.size.width * CGFloat(stat.percentage) / 100.0))
                                            }
                                        }
                                        .frame(height: 8)

                                        if connection.sufficiencyTier == .descriptiveComparison {
                                            Text("Entries without this tag: \(stat.comparisonPercentage)% (\(stat.comparisonCount) of \(connection.comparisonEntriesCount))")
                                                .font(.system(.caption2, design: .default))
                                                .foregroundColor(theme.textSecondary)
                                        }
                                    }
                                }

                                if connection.sufficiencyTier < .descriptiveComparison {
                                    Text("Comparison with entries without this tag appears once both groups have at least 10 check-ins across 5 days.")
                                        .font(.system(.caption2, design: .default))
                                        .foregroundColor(theme.textSecondary)
                                        .padding(.top, 4)
                                }
                            }
                        }

                        // Matching entries
                        let uniqueEntries = deduplicatedEntries
                        let visibleEntries = showAllEntries ? uniqueEntries : Array(uniqueEntries.prefix(3))
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Matching Entries (\(uniqueEntries.count))")
                                    .font(.system(.subheadline, design: .serif))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)
                                Spacer()
                                if uniqueEntries.count > 3 {
                                    Button(showAllEntries ? "Show less" : "More (\(uniqueEntries.count))") {
                                        showAllEntries.toggle()
                                    }
                                    .font(.system(.caption, design: .default))
                                    .fontWeight(.semibold)
                                    .foregroundColor(themeManager.activeAccent(isDark: isDark))
                                }
                            }

                            ForEach(visibleEntries) { entry in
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
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle(connection.tag.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(themeManager.activeAccent(isDark: isDark))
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
