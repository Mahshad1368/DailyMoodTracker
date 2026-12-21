import SwiftUI

struct WeeklyStoriesArchiveView: View {
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var archiveStore = WeeklyStoryArchiveStore.shared
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedStory: ArchivedWeeklyStory? = nil
    @State private var sharePreviewStory: ArchivedWeeklyStory? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func categoryColor(_ category: SpectrumMoodCategory?) -> Color {
        category?.mutedAccentColor ?? themeManager.activeAccent(isDark: isDark)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                let groups = archiveStore.groupedStories()
                if groups.isEmpty {
                    VStack(spacing: 14) {
                        MoodEmojiView(emoji: "🌿", style: .clay, size: 54)
                        Text(L10n.string("Your weekly stories will appear here."))
                            .font(AppFont.subheadline(design: .serif))
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(group.title)
                                        .font(AppFont.subheadline(design: .serif))
                                        .fontWeight(.semibold)
                                        .foregroundColor(theme.textSecondary)
                                        .padding(.horizontal, 4)

                                    ForEach(group.stories) { story in
                                        let accent = categoryColor(story.dominantCategory)
                                        InsightsSurfaceCard(isDark: isDark, padding: 14) {
                                            HStack(spacing: 12) {
                                                Button(action: { selectedStory = story }) {
                                                    HStack(spacing: 12) {
                                                        ZStack {
                                                            Circle()
                                                                .fill(accent.opacity(0.16))
                                                                .frame(width: 48, height: 48)
                                                            MoodEmojiView(
                                                                emoji: story.dominantEmoji ?? "🌿",
                                                                style: .clay,
                                                                size: 32
                                                            )
                                                        }

                                                        VStack(alignment: .leading, spacing: 3) {
                                                            Text(story.localizedInterval())
                                                                .font(AppFont.caption(weight: .medium))
                                                                .foregroundColor(theme.textSecondary)

                                                            Text(story.localizedHeadline())
                                                                .font(AppFont.subheadline(weight: .semibold, design: .serif))
                                                                .foregroundColor(theme.textPrimary)
                                                                .lineLimit(1)

                                                            Text(story.localizedSummarySubtitle())
                                                                .font(AppFont.caption())
                                                                .foregroundColor(theme.textSecondary)
                                                                .lineLimit(2)

                                                            if archiveStore.hasReflection(for: story.id) {
                                                                Label(L10n.string("Reflection saved"), systemImage: "text.quote")
                                                                    .font(AppFont.font(size: 10, weight: .medium))
                                                                    .foregroundColor(accent)
                                                                    .padding(.top, 2)
                                                            }
                                                        }

                                                        Spacer(minLength: 4)
                                                    }
                                                    .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)

                                                Button(action: { sharePreviewStory = story }) {
                                                    Image(systemName: "square.and.arrow.up")
                                                        .font(.system(size: 14, weight: .medium))
                                                        .foregroundColor(accent)
                                                        .frame(width: 34, height: 34)
                                                        .background(Circle().fill(accent.opacity(0.12)))
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel(L10n.string("Share weekly summary"))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle(L10n.string("Weekly Stories"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) { dismiss() }
                        .foregroundColor(themeManager.activeAccent(isDark: isDark))
                }
            }
            .onAppear {
                archiveStore.reconcile(with: dataManager.entries)
            }
            .sheet(item: $sharePreviewStory) { story in
                WeeklySharePreviewView(
                    model: WeeklyShareCardModel.from(archivedStory: story, entries: dataManager.entries),
                    isDark: isDark
                )
            }
            .overlay {
                if let story = selectedStory {
                    WeeklyStoryView(
                        entries: dataManager.entries,
                        isDark: isDark,
                        referenceDate: story.anchorDate,
                        shouldRecordInArchive: false,
                        onDismiss: { selectedStory = nil },
                        onStartBreathing: { _ in selectedStory = nil }
                    )
                }
            }
        }
    }
}
