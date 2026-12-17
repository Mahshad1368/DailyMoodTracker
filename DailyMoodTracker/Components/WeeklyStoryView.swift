import SwiftUI

struct WeeklyStoryView: View {
    let entries: [MoodEntry]
    let isDark: Bool
    var referenceDate: Date = Date()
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
        WeeklyStoryEngine.build(allEntries: entries, userName: userName, referenceDate: referenceDate)
    }

    private var activeAccent: Color {
        themeManager.activeAccent(isDark: isDark)
    }

    private func slideColor(for slide: WeeklyStorySlide) -> Color {
        if let topDist = slide.distribution.first?.category {
            return categoryColor(topDist)
        }
        if let metricCat = slide.metrics.first(where: { $0.category != nil })?.category {
            return categoryColor(metricCat)
        }
        if let emoji = slide.highlightEmoji,
           let matched = SpectrumMoodCategory.allCases.first(where: { $0.emoji == emoji }) {
            return categoryColor(matched)
        }
        if slide.kind == .reflection {
            return categoryColor(.calm)
        }
        if let dom = report.dominantCategory {
            return categoryColor(dom)
        }
        return activeAccent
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
        let currentSlideColor = slideColor(for: slide)

        ZStack {
            DarkThemeBackground(isDark: isDark)

            currentSlideColor
                .opacity(isDark ? 0.22 : 0.14)
                .ignoresSafeArea()

            RadialGradient(
                colors: [currentSlideColor.opacity(isDark ? 0.34 : 0.24), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()

            VStack(spacing: 20) {
                // Progress Bars + Header
                VStack(spacing: 14) {
                    // Segmented Progress Indicator
                    HStack(spacing: 5) {
                        ForEach(0..<slides.count, id: \.self) { idx in
                            Capsule()
                                .fill(idx <= safeIndex ? currentSlideColor : theme.textPrimary.opacity(0.16))
                                .frame(height: 3.5)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Slide \(safeIndex + 1) of \(slides.count)")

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
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(theme.textSecondary)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                        }
                        .accessibilityLabel("Close Weekly Story")
                    }
                }

                // Slide Body (full-screen airy layout with left/right tap navigation)
                ZStack {
                    if slide.kind == .reflection && safeIndex > 0 {
                        // Tapping empty space on the left goes back without blocking the reflection TextField
                        GeometryReader { geo in
                            HStack(spacing: 0) {
                                Color.clear
                                    .contentShape(Rectangle())
                                    .frame(width: geo.size.width * 0.45)
                                    .onTapGesture {
                                        go(to: safeIndex - 1, total: slides.count)
                                    }
                                Spacer()
                            }
                        }
                    }

                    ScrollView(showsIndicators: false) {
                        slideContent(slide, accent: currentSlideColor)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                    }

                    if slide.kind != .reflection {
                        GeometryReader { geo in
                            HStack(spacing: 0) {
                                Color.clear
                                    .contentShape(Rectangle())
                                    .frame(width: geo.size.width * 0.35)
                                    .onTapGesture {
                                        if safeIndex > 0 {
                                            go(to: safeIndex - 1, total: slides.count)
                                        }
                                    }
                                    .accessibilityLabel("Previous slide")

                                Color.clear
                                    .contentShape(Rectangle())
                                    .frame(width: geo.size.width * 0.65)
                                    .onTapGesture {
                                        go(to: safeIndex + 1, total: slides.count)
                                    }
                                    .accessibilityLabel("Next slide")
                            }
                        }
                    } else if safeIndex > 0 {
                        // Left edge strip stays tappable even over ScrollView
                        HStack {
                            Color.clear
                                .contentShape(Rectangle())
                                .frame(width: 44)
                                .onTapGesture {
                                    go(to: safeIndex - 1, total: slides.count)
                                }
                                .accessibilityLabel("Previous slide")
                            Spacer()
                        }
                    }
                }

                // Footer Navigation
                HStack(spacing: 10) {
                    if slide.kind == .reflection {
                        Text("Tap left to go back")
                            .font(.system(.caption, design: .default))
                            .foregroundColor(theme.textSecondary.opacity(0.7))

                        Spacer()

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
                                .foregroundColor(currentSlideColor.accessibleForeground)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(currentSlideColor))
                        }
                    } else {
                        Text("Tap left or right")
                            .font(.system(.caption, design: .default))
                            .foregroundColor(theme.textSecondary.opacity(0.7))

                        Spacer()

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
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: safeIndex)
        .onAppear {
            reflectionText = UserDefaults.standard.string(forKey: reflectionStorageKey) ?? ""
            WeeklyStoryArchiveStore.shared.recordIfEligible(report: report)
        }
    }

    @ViewBuilder
    private func slideContent(_ slide: WeeklyStorySlide, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let emoji = slide.highlightEmoji, slide.kind == .weekInReview || slide.kind == .whatChanged || slide.kind == .connections {
                HStack {
                    Spacer()
                    MoodEmojiView(emoji: emoji, style: .clay, size: 84)
                    Spacer()
                }
                .padding(.vertical, 12)
            }

            VStack(alignment: .leading, spacing: 4) {
                if let subtitle = slide.subtitle {
                    Text(subtitle)
                        .font(.system(.caption, design: .default))
                        .fontWeight(.semibold)
                        .foregroundColor(accent)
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
