import AVFoundation
import Photos
import SwiftUI

struct WeeklyStoryView: View {
    let entries: [MoodEntry]
    let isDark: Bool
    var referenceDate: Date = Date()
    var shouldRecordInArchive: Bool = true
    let onDismiss: () -> Void
    let onStartBreathing: (MoodType) -> Void

    @AppStorage("userName") private var userName: String = ""
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var currentIndex: Int = 0
    @State private var reflectionText: String = ""
    @State private var isMemoryRevealed: Bool = false
    @State private var isPrivacyMode: Bool = false
    @State private var isPlayingAudio: Bool = false
    @State private var audioPlayer: AVAudioPlayer?
    @State private var audioDelegate: WeeklyStoryAudioDelegate?
    @State private var isSavingImage: Bool = false
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showingAlert: Bool = false
    @State private var shareItem: ShareableCardImage? = nil
    @State private var reflectionSavedFeedback: Bool = false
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
        if let cat = slide.accentCategory {
            return cat.mutedAccentColor
        }
        if let topDist = slide.distribution.first?.category {
            return topDist.mutedAccentColor
        }
        if let dom = report.dominantCategory {
            return dom.mutedAccentColor
        }
        return activeAccent
    }

    private var reflectionStorageKey: String {
        "weeklyStoryReflection_\(report.weekIdentifier)"
    }

    private var isInteractiveSlide: Bool {
        let slides = report.slides
        let safeIndex = min(max(0, currentIndex), max(0, slides.count - 1))
        let kind = slides[safeIndex].kind
        return kind == .memoryFromWeek || kind == .personalReflection || kind == .shareableRecap
    }

    var body: some View {
        let slides = report.slides
        let safeIndex = min(max(0, currentIndex), max(0, slides.count - 1))
        let slide = slides[safeIndex]
        let currentSlideColor = slideColor(for: slide)

        ZStack {
            DarkThemeBackground(isDark: isDark)

            currentSlideColor
                .opacity(isDark ? 0.18 : 0.11)
                .ignoresSafeArea()

            RadialGradient(
                colors: [currentSlideColor.opacity(isDark ? 0.28 : 0.18), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 420
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                // Progress Bars + Header
                VStack(spacing: 12) {
                    HStack(spacing: 5) {
                        ForEach(0..<slides.count, id: \.self) { idx in
                            Capsule()
                                .fill(idx <= safeIndex ? currentSlideColor : theme.textPrimary.opacity(0.16))
                                .frame(height: 3.5)
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L10n.format("Slide %lld of %lld", safeIndex + 1, slides.count))

                    HStack {
                        Text(L10n.string("Your Weekly Story"))
                            .font(AppFont.subheadline(weight: .semibold, design: .serif))
                            .foregroundColor(theme.textPrimary)

                        Spacer()

                        Button(action: {
                            stopAudioPlayback()
                            saveReflectionIfNonEmpty()
                            onDismiss()
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(theme.textSecondary)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                        }
                        .accessibilityLabel(L10n.string("Close Weekly Story"))
                    }
                }

                // Slide Body
                ZStack {
                    ScrollView(showsIndicators: false) {
                        slideContent(slide, accent: currentSlideColor, totalSlides: slides.count, safeIndex: safeIndex)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                    }

                    // Tap navigation only on non-interactive slides (never blocks memory, reflection, or share card)
                    if !isInteractiveSlide {
                        GeometryReader { _ in
                            HStack(spacing: 0) {
                                Color.clear
                                    .contentShape(Rectangle())
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .layoutPriority(0)
                                    .onTapGesture {
                                        handleSideTap(isLeading: true, safeIndex: safeIndex, total: slides.count)
                                    }
                                    .accessibilityLabel(L10n.string("Previous slide"))

                                Color.clear
                                    .contentShape(Rectangle())
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .layoutPriority(1)
                                    .onTapGesture {
                                        handleSideTap(isLeading: false, safeIndex: safeIndex, total: slides.count)
                                    }
                                    .accessibilityLabel(L10n.string("Next slide"))
                            }
                            .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                }

                // Footer Navigation
                footerControls(slide: slide, safeIndex: safeIndex, total: slides.count, accent: currentSlideColor)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: safeIndex)
        .onAppear {
            reflectionText = UserDefaults.standard.string(forKey: reflectionStorageKey) ?? ""
            if shouldRecordInArchive {
                WeeklyStoryArchiveStore.shared.recordIfEligible(report: report)
            }
        }
        .onDisappear {
            stopAudioPlayback()
        }
        .onChange(of: currentIndex) { _ in
            stopAudioPlayback()
            isReflectionFocused = false
        }
        .sheet(item: $shareItem) { item in
            WeeklyShareActivitySheet(activityItems: [item.image])
        }
        .alert(alertTitle, isPresented: $showingAlert) {
            Button(L10n.string("OK"), role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
    }

    // MARK: - Slide Content

    @ViewBuilder
    private func slideContent(
        _ slide: WeeklyStorySlide,
        accent: Color,
        totalSlides: Int,
        safeIndex: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if slide.kind == .personalOpening || slide.kind == .somethingInteresting || slide.kind == .whatChanged {
                if let emoji = slide.highlightEmoji {
                    HStack {
                        Spacer()
                        MoodEmojiView(emoji: emoji, style: .clay, size: slide.kind == .personalOpening ? 92 : 78)
                        Spacer()
                    }
                    .padding(.vertical, 10)
                }
            }

            if slide.kind != .shareableRecap {
                VStack(alignment: .leading, spacing: 5) {
                    if let subtitle = slide.subtitle {
                        Text(subtitle)
                            .font(AppFont.caption(weight: .semibold))
                            .foregroundColor(accent)
                    }

                    Text(slide.title)
                        .font(AppFont.title2(weight: .semibold, design: .serif))
                        .foregroundColor(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(slide.body)
                    .font(AppFont.subheadline())
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !slide.metrics.isEmpty {
                VStack(spacing: 8) {
                    ForEach(slide.metrics) { metric in
                        HStack {
                            if let cat = metric.category {
                                Circle()
                                    .fill(cat.mutedAccentColor)
                                    .frame(width: 8, height: 8)
                            }
                            Text(metric.label)
                                .font(AppFont.caption())
                                .foregroundColor(theme.textSecondary)
                            Spacer()
                            Text(metric.value)
                                .font(AppFont.subheadline(weight: .semibold))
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

            // Feeling of the Week: compact MoodOverviewCategoryStat bars with historical mutedAccentColor
            if slide.kind == .feelingOfWeek && !slide.distribution.isEmpty {
                VStack(spacing: 10) {
                    ForEach(slide.distribution.prefix(5)) { stat in
                        let barColor = stat.category.mutedAccentColor
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                MoodEmojiView(emoji: stat.category.emoji, style: .clay, size: 22)
                                Text(stat.category.displayName)
                                    .font(AppFont.subheadline(weight: .medium))
                                    .foregroundColor(theme.textPrimary)
                                Spacer()
                                Text("\(stat.count) (\(stat.percentage)%)")
                                    .font(AppFont.caption(weight: .semibold))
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
                .padding(.top, 4)
            }

            // Memory from the Week: privacy-aware reveal/hide + manual audio + graceful media fallback
            if slide.kind == .memoryFromWeek, let memory = slide.memoryEntry {
                memoryCard(entry: memory, accent: accent, safeIndex: safeIndex, totalSlides: totalSlides)
            }

            // Personal Reflection: contextual prompt + private TextField + Save/Skip
            if slide.kind == .personalReflection, let prompt = slide.reflectionPrompt {
                VStack(alignment: .leading, spacing: 12) {
                    Text(prompt)
                        .font(AppFont.subheadline(weight: .medium, design: .serif))
                        .foregroundColor(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    TextField(L10n.string("Write a brief note (optional)..."), text: $reflectionText, axis: .vertical)
                        .lineLimit(3...5)
                        .font(AppFont.subheadline())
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

                    if reflectionSavedFeedback {
                        Label(L10n.string("Reflection saved"), systemImage: "checkmark.circle.fill")
                            .font(AppFont.caption(weight: .medium))
                            .foregroundColor(accent)
                    }
                }
                .padding(.top, 4)
            }

            // Shareable Recap: live scaled 9:16 preview + Privacy Mode + Share + Save Image
            if slide.kind == .shareableRecap {
                shareableRecapContent(accent: accent)
            }
        }
    }

    @ViewBuilder
    private func memoryCard(
        entry: MoodEntry,
        accent: Color,
        safeIndex: Int,
        totalSlides: Int
    ) -> some View {
        let noteText = WeeklyStoryEngine.personalNoteText(for: entry)
        VStack(alignment: .leading, spacing: 12) {
            if !isMemoryRevealed {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        MoodEmojiView(emoji: entry.displayEmoji, style: .clay, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.resolvedMood.displayName)
                                .font(AppFont.subheadline(weight: .semibold))
                                .foregroundColor(theme.textPrimary)
                            Text(entry.formattedDateTime)
                                .font(AppFont.caption())
                                .foregroundColor(theme.textSecondary)
                        }
                    }

                    Text(L10n.string("This moment includes a personal memory. Reveal it when you have privacy."))
                        .font(AppFont.caption())
                        .foregroundColor(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button(action: {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                                isMemoryRevealed = true
                            }
                        }) {
                            Text(L10n.string("Reveal memory"))
                                .font(AppFont.subheadline(weight: .semibold))
                                .foregroundColor(accent.accessibleForeground)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(accent))
                        }

                        Button(action: {
                            go(to: safeIndex + 1, total: totalSlides)
                        }) {
                            Text(L10n.string("Skip"))
                                .font(AppFont.subheadline(weight: .medium))
                                .foregroundColor(theme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(theme.textPrimary.opacity(0.05))
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HStack(spacing: 8) {
                            MoodEmojiView(emoji: entry.displayEmoji, style: .clay, size: 28)
                            Text(entry.resolvedMood.displayName)
                                .font(AppFont.subheadline(weight: .semibold))
                                .foregroundColor(theme.textPrimary)
                        }
                        Spacer()
                        Button(action: {
                            stopAudioPlayback()
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                isMemoryRevealed = false
                            }
                        }) {
                            Text(L10n.string("Hide"))
                                .font(AppFont.caption(weight: .medium))
                                .foregroundColor(theme.textSecondary)
                        }
                    }

                    if entry.hasPhoto {
                        if let photoData = entry.resolvedPhotoData,
                           let uiImage = UIImage(data: photoData) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 210)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "photo")
                                    .foregroundColor(theme.textSecondary)
                                Text(L10n.string("Photo unavailable on this device."))
                                    .font(AppFont.caption())
                                    .foregroundColor(theme.textSecondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(theme.textPrimary.opacity(0.05))
                            )
                        }
                    }

                    if entry.hasAudio {
                        if let audioData = entry.resolvedAudioData {
                            Button(action: {
                                toggleAudioPlayback(data: audioData)
                            }) {
                                HStack(spacing: 10) {
                                    Image(systemName: isPlayingAudio ? "pause.circle.fill" : "play.circle.fill")
                                        .font(.system(size: 26))
                                        .foregroundColor(accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(isPlayingAudio ? L10n.string("Pause voice note") : L10n.string("Play voice note"))
                                            .font(AppFont.subheadline(weight: .medium))
                                            .foregroundColor(theme.textPrimary)
                                        if let duration = entry.audioDuration {
                                            Text(String(format: "%.0fs", duration))
                                                .font(AppFont.caption())
                                                .foregroundColor(theme.textSecondary)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(theme.textPrimary.opacity(0.05))
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "waveform")
                                    .foregroundColor(theme.textSecondary)
                                Text(L10n.string("Voice note unavailable on this device."))
                                    .font(AppFont.caption())
                                    .foregroundColor(theme.textSecondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(theme.textPrimary.opacity(0.05))
                            )
                        }
                    }

                    if !noteText.isEmpty {
                        Text(noteText)
                            .font(AppFont.subheadline())
                            .foregroundColor(theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(theme.textPrimary.opacity(0.05))
                )
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func shareableRecapContent(accent: Color) -> some View {
        let model = WeeklyShareCardModel.from(report: report)
        VStack(spacing: 14) {
            HStack {
                Spacer()
                WeeklyShareCardView(
                    model: model,
                    isPrivacyMode: isPrivacyMode,
                    isDark: isDark
                )
                .scaleEffect(0.62)
                .frame(width: 360 * 0.62, height: 640 * 0.62)
                .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.12), radius: 14, x: 0, y: 8)
                Spacer()
            }

            Toggle(isOn: $isPrivacyMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("Privacy Mode"))
                        .font(AppFont.subheadline(weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                    Text(L10n.string("Hides mood names, emojis, and counts."))
                        .font(AppFont.caption())
                        .foregroundColor(theme.textSecondary)
                }
            }
            .tint(Color(hex: "7E947A"))
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(theme.textPrimary.opacity(0.05))
            )

            HStack(spacing: 10) {
                Button(action: { shareRecapCard(model: model) }) {
                    Label(L10n.string("Share"), systemImage: "square.and.arrow.up")
                        .font(AppFont.subheadline(weight: .semibold))
                        .foregroundColor(theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(theme.textPrimary.opacity(0.08))
                        )
                }

                Button(action: { saveRecapCardToPhotos(model: model) }) {
                    Label(
                        isSavingImage ? L10n.string("Saving...") : L10n.string("Save Image"),
                        systemImage: "arrow.down.to.line"
                    )
                    .font(AppFont.subheadline(weight: .semibold))
                    .foregroundColor(accent.accessibleForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(accent)
                    )
                }
                .disabled(isSavingImage)
            }
        }
    }

    // MARK: - Footer Controls

    @ViewBuilder
    private func footerControls(
        slide: WeeklyStorySlide,
        safeIndex: Int,
        total: Int,
        accent: Color
    ) -> some View {
        HStack(spacing: 10) {
            if slide.kind == .personalReflection {
                if safeIndex > 0 {
                    Button(action: { go(to: safeIndex - 1, total: total) }) {
                        Image(systemName: layoutDirection == .rightToLeft ? "chevron.right" : "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                    }
                    .accessibilityLabel(L10n.string("Previous slide"))
                }

                Spacer()

                // Skip NEVER deletes or overwrites an existing saved reflection
                Button(action: {
                    isReflectionFocused = false
                    if safeIndex + 1 < total {
                        go(to: safeIndex + 1, total: total)
                    } else {
                        onDismiss()
                    }
                }) {
                    Text(L10n.string("Skip"))
                        .font(AppFont.subheadline(weight: .medium))
                        .foregroundColor(theme.textSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }

                Button(action: {
                    isReflectionFocused = false
                    saveReflectionIfNonEmpty()
                    reflectionSavedFeedback = true
                    if safeIndex + 1 < total {
                        go(to: safeIndex + 1, total: total)
                    } else {
                        onDismiss()
                    }
                }) {
                    Text(L10n.string("Save"))
                        .font(AppFont.subheadline(weight: .semibold))
                        .foregroundColor(accent.accessibleForeground)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(accent))
                }
            } else if slide.kind == .shareableRecap {
                if safeIndex > 0 {
                    Button(action: { go(to: safeIndex - 1, total: total) }) {
                        Image(systemName: layoutDirection == .rightToLeft ? "chevron.right" : "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                    }
                    .accessibilityLabel(L10n.string("Previous slide"))
                }

                Spacer()

                Button(action: {
                    onDismiss()
                }) {
                    Text(L10n.string("Finish"))
                        .font(AppFont.subheadline(weight: .semibold))
                        .foregroundColor(accent.accessibleForeground)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(accent))
                }
            } else if isInteractiveSlide {
                if safeIndex > 0 {
                    Button(action: { go(to: safeIndex - 1, total: total) }) {
                        Image(systemName: layoutDirection == .rightToLeft ? "chevron.right" : "chevron.left")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                    }
                    .accessibilityLabel(L10n.string("Previous slide"))
                }

                Spacer()

                if safeIndex + 1 < total {
                    Button(action: { go(to: safeIndex + 1, total: total) }) {
                        Text(L10n.string("Next"))
                            .font(AppFont.subheadline(weight: .semibold))
                            .foregroundColor(accent.accessibleForeground)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(accent))
                    }
                }
            } else {
                Text(L10n.string("Tap left or right"))
                    .font(AppFont.caption())
                    .foregroundColor(theme.textSecondary.opacity(0.7))

                Spacer()
            }
        }
    }

    // MARK: - Navigation & Actions

    private func handleSideTap(isLeading: Bool, safeIndex: Int, total: Int) {
        let isNext = !isLeading

        if isNext {
            if safeIndex + 1 < total {
                go(to: safeIndex + 1, total: total)
            }
        } else if safeIndex > 0 {
            go(to: safeIndex - 1, total: total)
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

    /// Saves reflection only when non-empty; never deletes an existing saved reflection on Skip/Close.
    private func saveReflectionIfNonEmpty() {
        let trimmed = reflectionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UserDefaults.standard.set(trimmed, forKey: reflectionStorageKey)
    }

    private func toggleAudioPlayback(data: Data) {
        if isPlayingAudio {
            stopAudioPlayback()
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let delegate = WeeklyStoryAudioDelegate {
                DispatchQueue.main.async {
                    self.isPlayingAudio = false
                }
            }
            audioDelegate = delegate
            let player = try AVAudioPlayer(data: data)
            player.delegate = delegate
            player.play()
            audioPlayer = player
            isPlayingAudio = true
        } catch {
            isPlayingAudio = false
        }
    }

    private func stopAudioPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
        audioDelegate = nil
        isPlayingAudio = false
    }

    @MainActor
    private func shareRecapCard(model: WeeklyShareCardModel) {
        guard let image = WeeklyShareCardRenderer.renderImage(
            model: model,
            isPrivacyMode: isPrivacyMode,
            isDark: isDark
        ) else {
            alertTitle = L10n.string("Could not create image")
            alertMessage = L10n.string("Please try again in a moment.")
            showingAlert = true
            return
        }
        shareItem = ShareableCardImage(image: image)
    }

    @MainActor
    private func saveRecapCardToPhotos(model: WeeklyShareCardModel) {
        guard !isSavingImage else { return }
        guard let image = WeeklyShareCardRenderer.renderImage(
            model: model,
            isPrivacyMode: isPrivacyMode,
            isDark: isDark
        ) else {
            alertTitle = L10n.string("Could not create image")
            alertMessage = L10n.string("Please try again in a moment.")
            showingAlert = true
            return
        }

        isSavingImage = true
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async {
                guard status == .authorized || status == .limited else {
                    isSavingImage = false
                    alertTitle = L10n.string("Photos Access Needed")
                    alertMessage = L10n.string("Allow Photo Library access in Settings to save your weekly recap card.")
                    showingAlert = true
                    return
                }

                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }) { success, error in
                    DispatchQueue.main.async {
                        isSavingImage = false
                        if success {
                            alertTitle = L10n.string("Saved to Photos")
                            alertMessage = L10n.string("Your weekly recap card has been saved.")
                        } else {
                            alertTitle = L10n.string("Could not save image")
                            alertMessage = error?.localizedDescription ?? L10n.string("Please try again in a moment.")
                        }
                        showingAlert = true
                    }
                }
            }
        }
    }
}

private final class WeeklyStoryAudioDelegate: NSObject, AVAudioPlayerDelegate {
    private let onFinish: () -> Void

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onFinish()
    }
}
