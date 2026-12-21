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
        VStack(alignment: .leading, spacing: 14) {
            InsightsSectionHeader(
                title: "Your Patterns",
                subtitle: rangeTitle,
                isDark: isDark
            )

            if patterns.isEmpty {
                let copy = PatternCopywriter.insufficientDataCopy()
                VStack(alignment: .leading, spacing: 4) {
                    Text(copy.headline)
                        .font(AppFont.subheadline(weight: .semibold, design: .serif))
                        .foregroundColor(theme.textPrimary)
                    Text(copy.description)
                        .font(AppFont.caption())
                        .foregroundColor(theme.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            } else {
                VStack(spacing: 14) {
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
                MoodEmojiView(emoji: emoji, style: .clay, size: 30)
                    .padding(.top, 2)
            } else {
                Image(systemName: pattern.type.iconName)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(themeManager.activeAccent(isDark: isDark))
                    .frame(width: 30, height: 30)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(pattern.headline)
                    .font(AppFont.subheadline(weight: .semibold, design: .serif))
                    .foregroundColor(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)

                Text(pattern.previewSummary)
                    .font(AppFont.caption())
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
    @State private var showMoments = false
    @State private var showDetails = false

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
        let accent = themeManager.activeAccent(isDark: isDark)
        let uniqueEntries = deduplicatedEntries

        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        // 2. Prominent centered clay emoji
                        if let emoji = pattern.iconEmoji {
                            MoodEmojiView(emoji: emoji, style: .clay, size: 60)
                                .padding(.top, 12)
                        }

                        // 3. Personalized headline + 4. Short readable description
                        VStack(spacing: 10) {
                            Text(pattern.headline)
                                .font(AppFont.title2(weight: .semibold, design: .serif))
                                .foregroundColor(theme.textPrimary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(pattern.description)
                                .font(AppFont.subheadline())
                                .foregroundColor(theme.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 8)

                        // 5. Gentle reflection question in a soft, calm callout (no heavy borders)
                        Text(pattern.reflection)
                            .font(AppFont.subheadline(weight: .medium, design: .serif))
                            .foregroundColor(theme.textPrimary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(accent.opacity(isDark ? 0.14 : 0.10))
                            )

                        // 6. Explore these moments
                        if !uniqueEntries.isEmpty {
                            VStack(spacing: 12) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.22)) {
                                        showMoments.toggle()
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(L10n.string("Explore these moments"))
                                            .font(AppFont.subheadline(weight: .semibold))
                                        Image(systemName: showMoments ? "chevron.up" : "chevron.down")
                                            .font(.caption.bold())
                                    }
                                    .foregroundColor(accent.accessibleForeground)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(accent)
                                    )
                                }
                                .buttonStyle(.plain)

                                if showMoments {
                                    VStack(spacing: 8) {
                                        ForEach(uniqueEntries) { entry in
                                            Button(action: { selectedEntry = entry }) {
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
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 11)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 12)
                                                        .fill((isDark ? Color.white : Color.black).opacity(isDark ? 0.05 : 0.035))
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }

                        // 7. Collapsible "View details" hidden by default
                        if !pattern.metrics.isEmpty || pattern.dateRangeText != nil {
                            VStack(spacing: 12) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showDetails.toggle()
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(L10n.string("View details"))
                                            .font(AppFont.caption(weight: .medium))
                                        Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                                            .font(.caption2.bold())
                                    }
                                    .foregroundColor(theme.textSecondary)
                                    .padding(.vertical, 4)
                                }
                                .buttonStyle(.plain)

                                if showDetails {
                                    VStack(spacing: 10) {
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

                                        if let dateRangeText = pattern.dateRangeText {
                                            HStack {
                                                Text(L10n.string("Date range"))
                                                    .font(AppFont.caption())
                                                    .foregroundColor(theme.textSecondary)
                                                Spacer()
                                                Text(dateRangeText)
                                                    .font(AppFont.caption(weight: .medium))
                                                    .foregroundColor(theme.textSecondary)
                                            }
                                        }
                                    }
                                    .padding(14)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill((isDark ? Color.white : Color.black).opacity(isDark ? 0.04 : 0.03))
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) { dismiss() }
                        .foregroundColor(accent)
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
