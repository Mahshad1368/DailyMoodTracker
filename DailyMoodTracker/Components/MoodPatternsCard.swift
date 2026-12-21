import SwiftUI

struct MoodPatternsCard: View {
    let patterns: [MoodPatternObservation]
    let rangeTitle: String
    let isDark: Bool

    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedPattern: MoodPatternObservation? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            InsightsSectionHeader(
                title: "Your Patterns",
                subtitle: rangeTitle,
                isDark: isDark
            )

            if patterns.isEmpty {
                Text(L10n.string("Not enough check-ins across multiple days to spot patterns yet."))
                    .font(AppFont.caption())
                    .foregroundColor(theme.textSecondary)
            } else {
                VStack(spacing: 12) {
                    ForEach(patterns) { pattern in
                        Button(action: { selectedPattern = pattern }) {
                            MoodPatternRow(pattern: pattern, isDark: isDark)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .sheet(item: $selectedPattern) { pattern in
            MoodPatternDetailSheet(pattern: pattern, isDark: isDark)
                .environmentObject(dataManager)
        }
    }
}

struct MoodPatternRow: View {
    let pattern: MoodPatternObservation
    let isDark: Bool

    @ObservedObject private var themeManager = MoodThemeManager.shared

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let emoji = pattern.iconEmoji {
                MoodEmojiView(emoji: emoji, style: .clay, size: 28)
                    .padding(.top, 2)
            } else {
                Image(systemName: pattern.type.iconName)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(themeManager.activeAccent(isDark: isDark))
                    .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(pattern.title)
                        .font(AppFont.subheadline(weight: .semibold, design: .serif))
                        .foregroundColor(theme.textPrimary)

                    Text(pattern.type.label)
                        .font(AppFont.font(size: 10, weight: .semibold))
                        .foregroundColor(themeManager.activeAccent(isDark: isDark))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(themeManager.activeAccent(isDark: isDark).opacity(0.14)))
                }

                Text(pattern.message)
                    .font(AppFont.subheadline())
                    .foregroundColor(theme.textSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.forward")
                .font(.caption2.bold())
                .foregroundColor(theme.textSecondary.opacity(0.55))
                .padding(.top, 6)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct MoodPatternDetailSheet: View {
    let pattern: MoodPatternObservation
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedEntry: MoodEntry? = nil
    @State private var showAllEntries = false

    private var deduplicatedEntries: [MoodEntry] {
        var seen = Set<String>()
        return pattern.supportingEntries.filter { entry in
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
                        HStack(spacing: 12) {
                            if let emoji = pattern.iconEmoji {
                                MoodEmojiView(emoji: emoji, style: .clay, size: 36)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pattern.type.label)
                                    .font(AppFont.caption(weight: .semibold))
                                    .foregroundColor(theme.textSecondary)
                                Text(pattern.title)
                                    .font(AppFont.title3(weight: .semibold, design: .serif))
                                    .foregroundColor(theme.textPrimary)
                            }
                        }

                        InsightsSurfaceCard(isDark: isDark, padding: 14) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(pattern.message)
                                    .font(AppFont.subheadline())
                                    .foregroundColor(theme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)

                                if let footnote = pattern.footnote {
                                    Text(footnote)
                                        .font(AppFont.caption2())
                                        .foregroundColor(theme.textSecondary)
                                }
                            }
                        }

                        if !pattern.metrics.isEmpty {
                            InsightsSurfaceCard(isDark: isDark, padding: 14) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(L10n.string("Supporting Data"))
                                        .font(AppFont.subheadline(weight: .semibold, design: .serif))
                                        .foregroundColor(theme.textPrimary)

                                    ForEach(pattern.metrics) { metric in
                                        HStack(spacing: 8) {
                                            if let cat = metric.category {
                                                Circle()
                                                    .fill(categoryColor(cat))
                                                    .frame(width: 8, height: 8)
                                            }
                                            Text(metric.label)
                                                .font(AppFont.caption())
                                                .foregroundColor(theme.textPrimary)
                                            Spacer()
                                            Text(metric.value)
                                                .font(AppFont.caption(weight: .semibold))
                                                .foregroundColor(theme.textSecondary)
                                        }
                                    }
                                }
                            }
                        }

                        let uniqueEntries = deduplicatedEntries
                        let visibleEntries = showAllEntries ? uniqueEntries : Array(uniqueEntries.prefix(3))
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(L10n.format("Supporting Check-ins (%lld)", uniqueEntries.count))
                                    .font(AppFont.subheadline(weight: .semibold, design: .serif))
                                    .foregroundColor(theme.textPrimary)
                                Spacer()
                                if uniqueEntries.count > 3 {
                                    Button(showAllEntries ? L10n.string("Show less") : L10n.format("More (%lld)", uniqueEntries.count)) {
                                        showAllEntries.toggle()
                                    }
                                    .font(AppFont.caption(weight: .semibold))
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
                                                    .font(AppFont.subheadline(weight: .medium))
                                                    .foregroundColor(theme.textPrimary)
                                                Text(entry.formattedDateTime)
                                                    .font(AppFont.caption2())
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
            .navigationTitle(L10n.string("Pattern Details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) { dismiss() }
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
