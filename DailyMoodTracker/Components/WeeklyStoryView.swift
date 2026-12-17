import SwiftUI

struct WeeklyStoryView: View {
    let entries: [MoodEntry]
    let isDark: Bool
    let onDismiss: () -> Void
    let onStartBreathing: (MoodType) -> Void

    @AppStorage("userName") private var userName: String = ""
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var currentIndex: Int = 0
    @State private var reflectionText: String = ""
    @FocusState private var isReflectionFocused: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var report: WeeklyStoryReport {
        WeeklyStoryEngine.build(allEntries: entries, userName: userName)
    }

    private var activeAccent: Color {
        themeManager.activeAccent(isDark: isDark)
    }

    private func categoryColor(_ category: SpectrumMoodCategory) -> Color {
        if let sm = SpectrumMood(rawValue: category.rawValue) {
            return themeManager.color(for: sm)
        }
        return category.v1MoodType.color
    }

    private var reflectionStorageKey: String {
        "weeklyStoryReflection_\(report.weekIdentifier)"
    }

    var body: some View {
        let slides = report.slides
        let safeIndex = min(max(0, currentIndex), max(0, slides.count - 1))
        let slide = slides[safeIndex]

        ZStack {
            // Softly frosted page underneath — tap outside to dismiss
            Rectangle()
                .fill(.ultraThinMaterial)
                .opacity(0.75)
                .overlay(Color.black.opacity(isDark ? 0.36 : 0.16))
                .ignoresSafeArea()
                .onTapGesture {
                    saveReflectionIfNeeded()
                    onDismiss()
                }

            VStack(spacing: 16) {
                // Header + Progress Bars
                VStack(spacing: 12) {
                    HStack {
                        Text("Your Weekly Story")
                            .font(.system(.subheadline, design: .serif))
                            .fontWeight(.semibold)
                            .foregroundColor(theme.textPrimary)

                        Spacer()

                        Button(action: {
                            saveReflectionIfNeeded()
                            onDismiss()
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(theme.textSecondary)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                        }
                        .accessibilityLabel("Close Weekly Story")
                    }

                    // Segmented Progress Indicator
                    HStack(spacing: 5) {
                        ForEach(0..<slides.count, id: \.self) { idx in
                            Capsule()
                                .fill(idx <= safeIndex ? activeAccent : theme.textPrimary.opacity(0.14))
                                .frame(height: 3.5)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Slide \(safeIndex + 1) of \(slides.count)")
                }

                // Slide Body
                ScrollView(showsIndicators: false) {
                    slideContent(slide)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                }
                .frame(maxHeight: 340)

                // Footer Navigation
                HStack(spacing: 10) {
                    if safeIndex > 0 {
                        Button(action: { go(to: safeIndex - 1, total: slides.count) }) {
                            Text("Back")
                                .font(.system(.subheadline, design: .default))
                                .fontWeight(.medium)
                                .foregroundColor(theme.textSecondary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(theme.textPrimary.opacity(0.08)))
                        }
                    } else {
                        Spacer().frame(width: 1)
                    }

                    Spacer()

                    if slide.kind == .reflection {
                        Button(action: {
                            reflectionText = ""
                            UserDefaults.standard.removeObject(forKey: reflectionStorageKey)
                            onDismiss()
                        }) {
                            Text("Skip")
                                .font(.system(.subheadline, design: .default))
                                .fontWeight(.medium)
                                .foregroundColor(theme.textSecondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                        }

                        Button(action: {
                            saveReflectionIfNeeded()
                            onDismiss()
                        }) {
                            Text("Done")
                                .font(.system(.subheadline, design: .default))
                                .fontWeight(.semibold)
                                .foregroundColor(activeAccent.accessibleForeground)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(activeAccent))
                        }
                    } else {
                        if let dom = report.dominantCategory, safeIndex == slides.count - 2 {
                            ShareLink(item: "\(dom.emoji) \(report.summarySubtitle) (\(report.formattedInterval)) on MoodFlex.") {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(theme.textPrimary)
                                    .frame(width: 38, height: 38)
                                    .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                            }
                            .accessibilityLabel("Share weekly summary")
                        }

                        Button(action: { go(to: safeIndex + 1, total: slides.count) }) {
                            Text("Next")
                                .font(.system(.subheadline, design: .default))
                                .fontWeight(.semibold)
                                .foregroundColor(activeAccent.accessibleForeground)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(activeAccent))
                        }
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 360)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 24)
                        .fill((isDark ? Color(hex: "2B332F") : Color(hex: "FFFDF9")).opacity(isDark ? 0.88 : 0.94))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(0.28), Color.white.opacity(0.08)]
                                : [Color.white.opacity(0.95), Color(hex: "D5D0C6").opacity(0.7)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.12), radius: 20, x: 0, y: 10)
            .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            reflectionText = UserDefaults.standard.string(forKey: reflectionStorageKey) ?? ""
        }
    }

    @ViewBuilder
    private func slideContent(_ slide: WeeklyStorySlide) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let emoji = slide.highlightEmoji, slide.kind == .weekInReview || slide.kind == .whatChanged || slide.kind == .connections {
                HStack {
                    Spacer()
                    MoodEmojiView(emoji: emoji, style: .clay, size: 68)
                    Spacer()
                }
                .padding(.top, 4)
            }

            VStack(alignment: .leading, spacing: 4) {
                if let subtitle = slide.subtitle {
                    Text(subtitle)
                        .font(.system(.caption, design: .default))
                        .fontWeight(.semibold)
                        .foregroundColor(activeAccent)
                }

                Text(slide.title)
                    .font(.system(.title2, design: .serif))
                    .fontWeight(.semibold)
                    .foregroundColor(theme.textPrimary)
            }

            Text(slide.body)
                .font(.system(.subheadline, design: .default))
                .foregroundColor(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !slide.metrics.isEmpty {
                VStack(spacing: 8) {
                    ForEach(slide.metrics) { metric in
                        HStack {
                            if let cat = metric.category {
                                Circle()
                                    .fill(categoryColor(cat))
                                    .frame(width: 8, height: 8)
                            }
                            Text(metric.label)
                                .font(.system(.caption, design: .default))
                                .foregroundColor(theme.textSecondary)
                            Spacer()
                            Text(metric.value)
                                .font(.system(.subheadline, design: .default))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.textPrimary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(theme.textPrimary.opacity(0.05))
                        )
                    }
                }
            }

            if !slide.distribution.isEmpty {
                VStack(spacing: 10) {
                    ForEach(slide.distribution.prefix(5)) { stat in
                        let barColor = categoryColor(stat.category)
                        VStack(alignment: .leading, spacing: 4) {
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
                            .frame(height: 7)
                        }
                    }
                }
            }

            if slide.kind == .reflection, let prompt = slide.reflectionPrompt {
                VStack(alignment: .leading, spacing: 10) {
                    Text(prompt)
                        .font(.system(.subheadline, design: .serif))
                        .fontWeight(.medium)
                        .foregroundColor(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    TextField("Write a brief note (optional)...", text: $reflectionText, axis: .vertical)
                        .lineLimit(2...4)
                        .font(.system(.subheadline, design: .default))
                        .foregroundColor(theme.textPrimary)
                        .focused($isReflectionFocused)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(theme.textPrimary.opacity(0.06))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(theme.textPrimary.opacity(0.12), lineWidth: 1)
                                )
                        )
                }
            }
        }
    }

    private func go(to index: Int, total: Int) {
        let clamped = min(max(0, index), max(0, total - 1))
        if reduceMotion {
            currentIndex = clamped
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                currentIndex = clamped
            }
        }
    }

    private func saveReflectionIfNeeded() {
        let trimmed = reflectionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: reflectionStorageKey)
        } else {
            UserDefaults.standard.set(trimmed, forKey: reflectionStorageKey)
        }
    }
}
