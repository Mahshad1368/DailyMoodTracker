import SwiftUI

struct WeeklyStoriesArchiveView: View {
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var archiveStore = WeeklyStoryArchiveStore.shared
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedStory: ArchivedWeeklyStory? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func categoryColor(_ category: SpectrumMoodCategory?) -> Color {
        guard let category else {
            return themeManager.activeAccent(isDark: isDark)
        }
        if let sm = SpectrumMood(rawValue: category.rawValue) {
            return themeManager.color(for: sm)
        }
        return category.v1MoodType.color
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                let groups = archiveStore.groupedStories()
                if groups.isEmpty {
                    VStack(spacing: 14) {
                        MoodEmojiView(emoji: "🌿", style: .clay, size: 54)
                        Text("Your weekly stories will appear here.")
                            .font(.system(.subheadline, design: .serif))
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
                                        .font(.system(.subheadline, design: .serif))
                                        .fontWeight(.semibold)
                                        .foregroundColor(theme.textSecondary)
                                        .padding(.horizontal, 4)

                                    ForEach(group.stories) { story in
                                        Button(action: { selectedStory = story }) {
                                            InsightsSurfaceCard(isDark: isDark, padding: 14) {
                                                HStack(spacing: 12) {
                                                    let accent = categoryColor(story.dominantCategory)
                                                    ZStack {
                                                        Circle()
                                                            .fill(accent.opacity(0.18))
                                                            .frame(width: 44, height: 44)
                                                        MoodEmojiView(
                                                            emoji: story.dominantEmoji ?? "🌿",
                                                            style: .clay,
                                                            size: 30
                                                        )
                                                    }

                                                    VStack(alignment: .leading, spacing: 3) {
                                                        Text(story.formattedInterval)
                                                            .font(.system(.subheadline, design: .serif))
                                                            .fontWeight(.semibold)
                                                            .foregroundColor(theme.textPrimary)

                                                        Text(story.summarySubtitle)
                                                            .font(.system(.caption, design: .default))
                                                            .foregroundColor(theme.textSecondary)
                                                            .lineLimit(2)

                                                        if archiveStore.hasReflection(for: story.id) {
                                                            Label("Reflection saved", systemImage: "text.quote")
                                                                .font(.system(size: 10, weight: .medium))
                                                                .foregroundColor(accent)
                                                                .padding(.top, 2)
                                                        }
                                                    }

                                                    Spacer(minLength: 4)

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
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle("Weekly Stories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(themeManager.activeAccent(isDark: isDark))
                }
            }
            .onAppear {
                archiveStore.reconcile(with: dataManager.entries)
            }
            .overlay {
                if let story = selectedStory {
                    WeeklyStoryView(
                        entries: dataManager.entries,
                        isDark: isDark,
                        referenceDate: story.anchorDate,
                        onDismiss: { selectedStory = nil },
                        onStartBreathing: { _ in selectedStory = nil }
                    )
                }
            }
        }
    }
}
