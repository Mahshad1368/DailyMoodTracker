import AVFoundation
import Combine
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

    @State private var currentIndex: Int = 0
    @State private var slideProgress: Double = 0
    @State private var isPressing: Bool = false
    @State private var touchDownDate: Date? = nil
    @State private var ignoreNextTapAfterHold: Bool = false
    @State private var dismissDragOffset: CGFloat = 0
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

    private let slideDuration: Double = 4.0
    private let timerTick: Double = 0.05
    private let progressTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    // Photographs have a dark scrim. The controls outside the postcard follow the app theme.
    private func colors(for slide: WeeklyStorySlide) -> ThemeColors {
        slide.kind == .shareableRecap && !isDark ? Color.lightTheme : Color.darkTheme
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
        if let dom = report.dominantCategory {
            return dom.mutedAccentColor
        }
        return activeAccent
    }

    private var isTimerPaused: Bool {
        isPressing || isPlayingAudio || isMemoryRevealed || shareItem != nil || showingAlert || isSavingImage
    }

    var body: some View {
        let report = self.report
        let slides = report.slides
        let safeIndex = min(max(0, currentIndex), max(0, slides.count - 1))
        let slide = slides[safeIndex]
        let theme = colors(for: slide)
        let currentSlideColor = slide.kind == .shareableRecap ? activeAccent : slideColor(for: slide)

        ZStack {
            if slide.kind == .shareableRecap {
                DarkThemeBackground(isDark: isDark)
            } else {
                WeeklyPhotograph(name: WeeklyBackdrop.name(
                    week: report.weekIdentifier,
                    mood: slide.accentCategory ?? report.dominantCategory,
                    isPrivate: false
                ))
                .overlay(Color.black.opacity(0.24))
                .ignoresSafeArea()
            }

            VStack(spacing: 16) {
                // Progress Bars + Header
                VStack(spacing: 12) {
                    HStack(spacing: 5) {
                        ForEach(0..<slides.count, id: \.self) { idx in
                            GeometryReader { geo in
                                let fillFraction: CGFloat = {
                                    if idx < safeIndex { return 1.0 }
                                    if idx == safeIndex { return CGFloat(min(1.0, max(0.0, slideProgress))) }
                                    return 0.0
                                }()
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(theme.textPrimary.opacity(0.16))
                                    Capsule()
                                        .fill(currentSlideColor)
                                        .frame(width: geo.size.width * fillFraction)
                                }
                            }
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

                // Slide Body: Instant Instagram-style left/right tap anywhere on screen
                GeometryReader { canvasGeo in
                    ScrollView(showsIndicators: false) {
                        slideContent(slide, accent: currentSlideColor, totalSlides: slides.count, safeIndex: safeIndex)
                            .frame(maxWidth: .infinity, minHeight: canvasGeo.size.height, alignment: slide.kind == .feelingOfWeek ? .leading : .topLeading)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                            .gesture(
                                SpatialTapGesture(coordinateSpace: .named("storyBody"))
                                    .onEnded { value in
                                        if ignoreNextTapAfterHold {
                                            ignoreNextTapAfterHold = false
                                            return
                                        }
                                        let isLeftTap = value.location.x < canvasGeo.size.width * 0.40
                                        handleSideTap(isLeading: isLeftTap, safeIndex: safeIndex, total: slides.count)
                                    }
                            )
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 0, coordinateSpace: .named("storyBody"))
                                    .onChanged { value in
                                        if touchDownDate == nil {
                                            touchDownDate = Date()
                                            ignoreNextTapAfterHold = false
                                        }
                                        if value.translation.height > 18 && value.translation.height > abs(value.translation.width) * 1.3 {
                                            dismissDragOffset = max(0, value.translation.height - 12)
                                            ignoreNextTapAfterHold = true
                                        } else if abs(value.translation.width) > 12 || abs(value.translation.height) > 12 {
                                            isPressing = false
                                        }
                                    }
                                    .onEnded { value in
                                        if let down = touchDownDate, Date().timeIntervalSince(down) >= 0.15 {
                                            ignoreNextTapAfterHold = true
                                        }
                                        touchDownDate = nil
                                        isPressing = false

                                        if dismissDragOffset > 90 || value.predictedEndTranslation.height > 180 {
                                            stopAudioPlayback()
                                            onDismiss()
                                        } else if dismissDragOffset > 0 {
                                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                                dismissDragOffset = 0
                                            }
                                        }
                                    }
                            )
                    }
                    .coordinateSpace(name: "storyBody")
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
        .offset(y: dismissDragOffset)
        .scaleEffect(max(0.90, 1.0 - (dismissDragOffset / 1600.0)))
        .opacity(max(0.45, 1.0 - Double(dismissDragOffset / 550.0)))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: safeIndex)
        .onReceive(progressTimer) { _ in
            if let down = touchDownDate, Date().timeIntervalSince(down) >= 0.15 {
                isPressing = true
                ignoreNextTapAfterHold = true
            }
            guard !slides.isEmpty, !isTimerPaused else { return }
            let step = timerTick / slideDuration
            if slideProgress + step < 1.0 {
                slideProgress += step
            } else if safeIndex + 1 < slides.count {
                slideProgress = 0
                go(to: safeIndex + 1, total: slides.count)
            } else {
                slideProgress = 1.0
            }
        }
        .onAppear {
            slideProgress = 0
            if shouldRecordInArchive {
                WeeklyStoryArchiveStore.shared.recordIfEligible(report: report)
            }
        }
        .onDisappear {
            stopAudioPlayback()
        }
        .onChange(of: currentIndex) { _ in
            stopAudioPlayback()
            slideProgress = 0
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

    @ViewBuilder
    private func tapZonesLayer(safeIndex: Int, total: Int) -> some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onTapGesture {
                    handleSideTap(isLeading: true, safeIndex: safeIndex, total: total)
                }

            Color.clear
                .contentShape(Rectangle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onTapGesture {
                    handleSideTap(isLeading: false, safeIndex: safeIndex, total: total)
                }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: - Slide Content

    @ViewBuilder
    private func slideContent(
        _ slide: WeeklyStorySlide,
        accent: Color,
        totalSlides: Int,
        safeIndex: Int
    ) -> some View {
        let theme = colors(for: slide)
        VStack(alignment: .leading, spacing: 14) {
            if slide.kind == .shareableRecap {
                Text(slide.title)
                    .font(AppFont.title3(weight: .semibold, design: .serif))
                    .foregroundColor(theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .center)

                shareableRecapContent(accent: accent)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    if let subtitle = slide.subtitle {
                        Text(subtitle)
                            .font(AppFont.caption(weight: .semibold))
                            .foregroundColor(.white.opacity(0.88))
                    }

                    Text(slide.title)
                        .font(AppFont.largeTitle(weight: .medium, design: .serif))
                        .foregroundColor(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(slide.body)
                    .font(AppFont.subheadline())
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if slide.kind == .feelingOfWeek, let emoji = slide.highlightEmoji {
                    MoodEmojiView(emoji: emoji, style: .clay, size: 38)
                }
                if slide.kind == .memoryFromWeek, let memory = slide.memoryEntry {
                    memoryCard(entry: memory, accent: accent, safeIndex: safeIndex, totalSlides: totalSlides)
                }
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
        let theme = Color.darkTheme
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
        let theme: ThemeColors = isDark ? Color.darkTheme : Color.lightTheme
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
        let theme = colors(for: slide)
        HStack(spacing: 10) {
            if slide.kind == .shareableRecap || safeIndex == total - 1 {
                if safeIndex > 0 {
                    Text(L10n.string("Tap left to go back"))
                        .font(AppFont.caption())
                        .foregroundColor(theme.textSecondary.opacity(0.7))
                }

                Spacer()

                Button(action: {
                    stopAudioPlayback()
                    onDismiss()
                }) {
                    Text(L10n.string("Done"))
                        .font(AppFont.subheadline(weight: .semibold))
                        .foregroundColor(accent.accessibleForeground)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(accent))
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
                    try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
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
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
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
