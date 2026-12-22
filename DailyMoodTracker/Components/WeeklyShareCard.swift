import Photos
import SwiftUI
import UIKit

enum WeeklyShareCardFamily: String, CaseIterable, Equatable {
    case organicOrbit
    case littleGarden
    case floatingMoments

    static func deterministic(for weekIdentifier: String) -> WeeklyShareCardFamily {
        let trimmed = weekIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .organicOrbit }
        let hash = trimmed.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let index = abs(hash) % allCases.count
        return allCases[index]
    }
}

struct WeeklyShareCardModel: Equatable {
    let weekIdentifier: String
    let formattedInterval: String
    let entryCount: Int
    let distinctDaysCount: Int
    let primaryEmoji: String
    let supportingEmojis: [String]
    let headline: String
    let topMoodNames: [String]
    let dominantCategory: SpectrumMoodCategory?
    let secondaryCategory: SpectrumMoodCategory?

    var family: WeeklyShareCardFamily {
        WeeklyShareCardFamily.deterministic(for: weekIdentifier)
    }

    init(
        weekIdentifier: String = "",
        formattedInterval: String,
        entryCount: Int,
        distinctDaysCount: Int,
        primaryEmoji: String,
        supportingEmojis: [String],
        headline: String,
        topMoodNames: [String],
        dominantCategory: SpectrumMoodCategory?,
        secondaryCategory: SpectrumMoodCategory?
    ) {
        self.weekIdentifier = weekIdentifier
        self.formattedInterval = formattedInterval
        self.entryCount = entryCount
        self.distinctDaysCount = distinctDaysCount
        self.primaryEmoji = primaryEmoji
        self.supportingEmojis = supportingEmojis
        self.headline = headline
        self.topMoodNames = topMoodNames
        self.dominantCategory = dominantCategory
        self.secondaryCategory = secondaryCategory
    }

    static func from(report: WeeklyStoryReport) -> WeeklyShareCardModel {
        WeeklyShareCardModel(
            weekIdentifier: report.weekIdentifier,
            formattedInterval: report.formattedInterval,
            entryCount: report.entryCount,
            distinctDaysCount: report.distinctDaysCount,
            primaryEmoji: report.dominantDisplayEmoji ?? report.dominantCategory?.emoji ?? "🌿",
            supportingEmojis: report.supportingEmojis,
            headline: report.shareHeadline,
            topMoodNames: report.topMoodNames,
            dominantCategory: report.dominantCategory,
            secondaryCategory: report.secondaryCategory
        )
    }

    static func from(
        archivedStory: ArchivedWeeklyStory,
        entries: [MoodEntry],
        calendar: Calendar = .current
    ) -> WeeklyShareCardModel {
        let report = WeeklyStoryEngine.build(
            allEntries: entries,
            userName: "",
            referenceDate: archivedStory.anchorDate,
            calendar: calendar
        )
        if report.entryCount > 0 {
            return WeeklyShareCardModel(
                weekIdentifier: archivedStory.id,
                formattedInterval: archivedStory.localizedInterval(calendar: calendar),
                entryCount: report.entryCount,
                distinctDaysCount: report.distinctDaysCount,
                primaryEmoji: report.dominantDisplayEmoji ?? archivedStory.dominantEmoji ?? "🌿",
                supportingEmojis: report.supportingEmojis,
                headline: report.shareHeadline,
                topMoodNames: report.topMoodNames,
                dominantCategory: report.dominantCategory ?? archivedStory.dominantCategory,
                secondaryCategory: report.secondaryCategory
            )
        }
        let fallbackTheme: WeeklyStoryTheme = archivedStory.dominantCategory.map { WeeklyStoryTheme(category: $0) } ?? .empty
        return WeeklyShareCardModel(
            weekIdentifier: archivedStory.id,
            formattedInterval: archivedStory.localizedInterval(calendar: calendar),
            entryCount: archivedStory.entryCount,
            distinctDaysCount: archivedStory.distinctDaysCount,
            primaryEmoji: archivedStory.dominantEmoji ?? archivedStory.dominantCategory?.emoji ?? "🌿",
            supportingEmojis: [],
            headline: WeeklyStoryEngine.shareCardHeadline(for: fallbackTheme),
            topMoodNames: archivedStory.dominantCategory.map { [$0.displayName] } ?? [],
            dominantCategory: archivedStory.dominantCategory,
            secondaryCategory: nil
        )
    }
}

struct WeeklyShareCardView: View {
    let model: WeeklyShareCardModel
    let isPrivacyMode: Bool
    let isDark: Bool

    private var palette: WeeklyShareCardPalette {
        WeeklyShareCardPalette.resolve(
            dominant: model.dominantCategory,
            secondary: model.secondaryCategory,
            isPrivacyMode: isPrivacyMode,
            isDark: isDark
        )
    }

    private var privacyHeadline: String {
        if model.distinctDaysCount == 7 {
            return L10n.string("A moment for myself, every day.")
        }
        return L10n.string("Quiet moments of self-reflection.")
    }

    private var summaryLine: String {
        let checkInsText = model.entryCount == 1
            ? L10n.string("1 check-in")
            : L10n.format("%lld check-ins", model.entryCount)
        let daysText = model.distinctDaysCount == 1
            ? L10n.string("1 day")
            : L10n.format("%lld days", model.distinctDaysCount)
        return L10n.format("%@ · %@", checkInsText, daysText)
    }

    var body: some View {
        ZStack {
            // Scandinavian muted matte backdrop (no neon, no glow)
            LinearGradient(
                colors: [palette.backgroundTop, palette.backgroundBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            familyBackdrop

            VStack(spacing: 0) {
                // Top: subtle MoodFlex branding + localized date range
                VStack(spacing: 6) {
                    Text(L10n.string("WEEKLY RECAP"))
                        .font(AppFont.font(size: 11, weight: .semibold))
                        .tracking(1.6)
                        .foregroundColor(palette.accentMuted)

                    Text(model.formattedInterval)
                        .font(AppFont.font(size: 13, weight: .medium))
                        .foregroundColor(palette.textSecondary)
                }
                .padding(.top, 44)

                Spacer()

                // Center: family-specific Scandinavian matte composition with untinted clay emojis
                familyHeroComposition
                    .frame(height: 224)

                Spacer()
                    .frame(height: 24)

                // Below: short first-person emotional headline + optional check-in/days/top-moods summary
                VStack(spacing: 12) {
                    Text(isPrivacyMode ? privacyHeadline : model.headline)
                        .font(AppFont.font(size: 24, weight: .semibold, design: .serif))
                        .foregroundColor(palette.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)

                    if !isPrivacyMode {
                        Text(summaryLine)
                            .font(AppFont.font(size: 13, weight: .medium))
                            .foregroundColor(palette.textSecondary)

                        if !model.topMoodNames.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(model.topMoodNames.prefix(3), id: \.self) { name in
                                    Text(name)
                                        .font(AppFont.font(size: 11, weight: .medium))
                                        .foregroundColor(palette.textPrimary.opacity(0.85))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            Capsule()
                                                .fill(palette.pillFill)
                                                .overlay(
                                                    Capsule()
                                                        .strokeBorder(palette.medallionStroke, lineWidth: 0.75)
                                                )
                                        )
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                }
                .padding(.horizontal, 30)

                Spacer()

                // Bottom: understated MoodFlex wordmark
                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.accentMuted)
                        .frame(width: 6, height: 6)
                    Text("MoodFlex")
                        .font(AppFont.font(size: 13, weight: .semibold, design: .serif))
                        .foregroundColor(palette.textSecondary)
                }
                .padding(.bottom, 36)
            }
        }
        .frame(width: 360, height: 640)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder
    private var familyBackdrop: some View {
        switch model.family {
        case .organicOrbit:
            ZStack {
                Circle()
                    .fill(palette.accentSoft)
                    .frame(width: 280, height: 280)
                    .offset(x: 96, y: -175)

                Circle()
                    .fill(palette.secondarySoft)
                    .frame(width: 240, height: 240)
                    .offset(x: -102, y: 185)

                Circle()
                    .trim(from: 0.08, to: 0.44)
                    .stroke(palette.accentMuted.opacity(0.16), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .frame(width: 320, height: 320)
                    .offset(x: -60, y: -120)
            }

        case .littleGarden:
            ZStack {
                Ellipse()
                    .fill(palette.accentSoft)
                    .frame(width: 320, height: 220)
                    .rotationEffect(.degrees(-14))
                    .offset(x: -60, y: -195)

                Ellipse()
                    .fill(palette.secondarySoft)
                    .frame(width: 300, height: 240)
                    .rotationEffect(.degrees(18))
                    .offset(x: 75, y: 205)

                BotanicalLeafShape()
                    .fill(palette.accentMuted.opacity(0.12))
                    .frame(width: 110, height: 190)
                    .rotationEffect(.degrees(-28))
                    .offset(x: -115, y: 155)

                BotanicalLeafShape()
                    .fill(palette.secondarySoft.opacity(1.2))
                    .frame(width: 90, height: 160)
                    .rotationEffect(.degrees(32))
                    .offset(x: 118, y: 145)
            }

        case .floatingMoments:
            ZStack {
                RoundedRectangle(cornerRadius: 72, style: .continuous)
                    .fill(palette.accentSoft)
                    .frame(width: 240, height: 240)
                    .rotationEffect(.degrees(18))
                    .offset(x: 105, y: -165)

                RoundedRectangle(cornerRadius: 64, style: .continuous)
                    .fill(palette.secondarySoft)
                    .frame(width: 210, height: 210)
                    .rotationEffect(.degrees(-14))
                    .offset(x: -105, y: 175)

                SculpturalStarShape()
                    .fill(palette.accentMuted.opacity(0.18))
                    .frame(width: 34, height: 34)
                    .offset(x: -108, y: -145)

                SculpturalStarShape()
                    .fill(palette.accentMuted.opacity(0.14))
                    .frame(width: 24, height: 24)
                    .offset(x: 112, y: 120)
            }
        }
    }

    @ViewBuilder
    private var familyHeroComposition: some View {
        switch model.family {
        case .organicOrbit:
            ZStack {
                Circle()
                    .strokeBorder(palette.medallionStroke, style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                    .frame(width: 222, height: 222)

                Circle()
                    .fill(palette.medallionFill)
                    .frame(width: 172, height: 172)
                    .overlay(
                        Circle()
                            .strokeBorder(palette.medallionStroke, lineWidth: 1)
                    )

                if isPrivacyMode {
                    MoodEmojiView(emoji: "🌿", style: .clay, size: 104)
                } else {
                    let supports = Array(model.supportingEmojis.prefix(3))
                    if supports.count >= 1 {
                        MoodEmojiView(emoji: supports[0], style: .clay, size: 42)
                            .offset(x: -82, y: -58)
                            .opacity(0.92)
                    }
                    if supports.count >= 2 {
                        MoodEmojiView(emoji: supports[1], style: .clay, size: 38)
                            .offset(x: 84, y: -44)
                            .opacity(0.88)
                    }
                    if supports.count >= 3 {
                        MoodEmojiView(emoji: supports[2], style: .clay, size: 34)
                            .offset(x: 68, y: 68)
                            .opacity(0.84)
                    }
                    MoodEmojiView(emoji: model.primaryEmoji, style: .clay, size: 112)
                }
            }

        case .littleGarden:
            ZStack {
                BotanicalLeafShape()
                    .fill(palette.medallionFill)
                    .frame(width: 118, height: 184)
                    .rotationEffect(.degrees(-26))
                    .offset(x: -44, y: 14)

                BotanicalLeafShape()
                    .fill(palette.secondarySoft)
                    .frame(width: 118, height: 184)
                    .rotationEffect(.degrees(26))
                    .offset(x: 44, y: 14)

                Circle()
                    .fill(palette.medallionFill)
                    .frame(width: 162, height: 162)
                    .overlay(
                        Circle()
                            .strokeBorder(palette.medallionStroke, lineWidth: 1)
                    )

                if isPrivacyMode {
                    MoodEmojiView(emoji: "🌿", style: .clay, size: 102)
                } else {
                    let supports = Array(model.supportingEmojis.prefix(3))
                    if supports.count >= 1 {
                        MoodEmojiView(emoji: supports[0], style: .clay, size: 40)
                            .offset(x: -80, y: 44)
                            .opacity(0.92)
                    }
                    if supports.count >= 2 {
                        MoodEmojiView(emoji: supports[1], style: .clay, size: 38)
                            .offset(x: 80, y: 44)
                            .opacity(0.88)
                    }
                    if supports.count >= 3 {
                        MoodEmojiView(emoji: supports[2], style: .clay, size: 32)
                            .offset(x: 0, y: -88)
                            .opacity(0.86)
                    }
                    MoodEmojiView(emoji: model.primaryEmoji, style: .clay, size: 110)
                }
            }

        case .floatingMoments:
            ZStack {
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                    .fill(palette.medallionFill)
                    .frame(width: 168, height: 168)
                    .rotationEffect(.degrees(-7))
                    .overlay(
                        RoundedRectangle(cornerRadius: 42, style: .continuous)
                            .strokeBorder(palette.medallionStroke, lineWidth: 1)
                            .rotationEffect(.degrees(-7))
                    )

                SculpturalStarShape()
                    .fill(palette.accentMuted.opacity(0.28))
                    .frame(width: 22, height: 22)
                    .offset(x: 84, y: -76)

                SculpturalStarShape()
                    .fill(palette.accentMuted.opacity(0.22))
                    .frame(width: 16, height: 16)
                    .offset(x: -88, y: 70)

                if isPrivacyMode {
                    MoodEmojiView(emoji: "🌿", style: .clay, size: 102)
                } else {
                    let supports = Array(model.supportingEmojis.prefix(3))
                    if supports.count >= 1 {
                        MoodEmojiView(emoji: supports[0], style: .clay, size: 42)
                            .offset(x: -86, y: -48)
                            .opacity(0.92)
                    }
                    if supports.count >= 2 {
                        MoodEmojiView(emoji: supports[1], style: .clay, size: 36)
                            .offset(x: 86, y: 52)
                            .opacity(0.88)
                    }
                    if supports.count >= 3 {
                        MoodEmojiView(emoji: supports[2], style: .clay, size: 32)
                            .offset(x: -44, y: 84)
                            .opacity(0.84)
                    }
                    MoodEmojiView(emoji: model.primaryEmoji, style: .clay, size: 112)
                }
            }
        }
    }
}

private struct BotanicalLeafShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let top = CGPoint(x: rect.midX, y: rect.minY)
        let bottom = CGPoint(x: rect.midX, y: rect.maxY)
        path.move(to: bottom)
        path.addQuadCurve(
            to: top,
            control: CGPoint(x: rect.minX, y: rect.midY * 0.9)
        )
        path.addQuadCurve(
            to: bottom,
            control: CGPoint(x: rect.maxX, y: rect.midY * 0.9)
        )
        path.closeSubpath()
        return path
    }
}

private struct SculpturalStarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width * 0.5
        let ry = rect.height * 0.5
        path.move(to: CGPoint(x: c.x, y: c.y - ry))
        path.addQuadCurve(to: CGPoint(x: c.x + rx, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + ry), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x - rx, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - ry), control: c)
        path.closeSubpath()
        return path
    }
}

private struct WeeklyShareCardPalette {
    let backgroundTop: Color
    let backgroundBottom: Color
    let accentSoft: Color
    let secondarySoft: Color
    let medallionFill: Color
    let medallionStroke: Color
    let pillFill: Color
    let accentMuted: Color
    let textPrimary: Color
    let textSecondary: Color

    static func resolve(
        dominant: SpectrumMoodCategory?,
        secondary: SpectrumMoodCategory?,
        isPrivacyMode: Bool,
        isDark: Bool
    ) -> WeeklyShareCardPalette {
        let baseAccent: Color
        let secondaryAccent: Color

        if isPrivacyMode {
            // Neutral botanical sage / olive palette
            baseAccent = Color(hex: "7E947A")
            secondaryAccent = Color(hex: "98A68E")
        } else {
            baseAccent = dominant?.mutedAccentColor ?? Color(hex: "8EAD9C")
            secondaryAccent = secondary?.mutedAccentColor ?? baseAccent
        }

        if isDark {
            return WeeklyShareCardPalette(
                backgroundTop: isPrivacyMode ? Color(hex: "1B201C") : Color(hex: "1B1D21"),
                backgroundBottom: isPrivacyMode ? Color(hex: "141815") : Color(hex: "131519"),
                accentSoft: baseAccent.opacity(0.14),
                secondarySoft: secondaryAccent.opacity(0.10),
                medallionFill: baseAccent.opacity(0.13),
                medallionStroke: Color.white.opacity(0.10),
                pillFill: Color.white.opacity(0.08),
                accentMuted: baseAccent.opacity(0.95),
                textPrimary: Color(hex: "F3F1EC"),
                textSecondary: Color(hex: "B9B7B0")
            )
        } else {
            return WeeklyShareCardPalette(
                backgroundTop: isPrivacyMode ? Color(hex: "F4F5EF") : Color(hex: "F7F4EE"),
                backgroundBottom: isPrivacyMode ? Color(hex: "EAECE3") : Color(hex: "EFEAE0"),
                accentSoft: baseAccent.opacity(0.16),
                secondarySoft: secondaryAccent.opacity(0.11),
                medallionFill: baseAccent.opacity(0.12),
                medallionStroke: Color.black.opacity(0.07),
                pillFill: Color.white.opacity(0.65),
                accentMuted: baseAccent,
                textPrimary: Color(hex: "242624"),
                textSecondary: Color(hex: "636560")
            )
        }
    }
}

enum WeeklyShareCardRenderer {
    static let logicalSize = CGSize(width: 360, height: 640)
    static let exportScale: CGFloat = 3.0 // 360x640 @ 3x = exact 1080x1920 px

    @MainActor
    static func renderImage(
        model: WeeklyShareCardModel,
        isPrivacyMode: Bool,
        isDark: Bool
    ) -> UIImage? {
        let isRTL = AppLanguage.currentCode == AppLanguage.fa.rawValue
        let content = WeeklyShareCardView(
            model: model,
            isPrivacyMode: isPrivacyMode,
            isDark: isDark
        )
        .frame(width: logicalSize.width, height: logicalSize.height)
        .environment(\.locale, AppLanguage.currentLocale)
        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)

        let renderer = ImageRenderer(content: content)
        renderer.scale = exportScale
        renderer.proposedSize = ProposedViewSize(logicalSize)
        return renderer.uiImage
    }

    @MainActor
    static func renderPNGData(
        model: WeeklyShareCardModel,
        isPrivacyMode: Bool,
        isDark: Bool
    ) -> Data? {
        renderImage(model: model, isPrivacyMode: isPrivacyMode, isDark: isDark)?.pngData()
    }
}

struct WeeklySharePreviewView: View {
    let model: WeeklyShareCardModel
    let isDark: Bool
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var isPrivacyMode: Bool = false
    @State private var isSaving: Bool = false
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showingAlert: Bool = false
    @State private var shareItem: ShareableCardImage? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // Scaled 9:16 Live Preview
                        WeeklyShareCardView(
                            model: model,
                            isPrivacyMode: isPrivacyMode,
                            isDark: isDark
                        )
                        .scaleEffect(0.72)
                        .frame(width: 360 * 0.72, height: 640 * 0.72)
                        .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.10), radius: 18, x: 0, y: 10)

                        // Privacy Mode Toggle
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
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(theme.textPrimary.opacity(0.05))
                        )

                        // Share & Save Image Actions
                        HStack(spacing: 12) {
                            Button(action: shareCard) {
                                Label(L10n.string("Share"), systemImage: "square.and.arrow.up")
                                    .font(AppFont.subheadline(weight: .semibold))
                                    .foregroundColor(theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(theme.textPrimary.opacity(0.08))
                                    )
                            }

                            Button(action: saveToPhotos) {
                                Label(
                                    isSaving ? L10n.string("Saving...") : L10n.string("Save Image"),
                                    systemImage: "arrow.down.to.line"
                                )
                                .font(AppFont.subheadline(weight: .semibold))
                                .foregroundColor(Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill((model.dominantCategory?.mutedAccentColor ?? Color(hex: "7E947A")))
                                )
                            }
                            .disabled(isSaving)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(L10n.string("Weekly Recap"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) {
                        if let onClose {
                            onClose()
                        } else {
                            dismiss()
                        }
                    }
                }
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
    }

    @MainActor
    private func shareCard() {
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
    private func saveToPhotos() {
        guard !isSaving else { return }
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

        isSaving = true
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async {
                guard status == .authorized || status == .limited else {
                    isSaving = false
                    alertTitle = L10n.string("Photos Access Needed")
                    alertMessage = L10n.string("Allow Photo Library access in Settings to save your weekly recap card.")
                    showingAlert = true
                    return
                }

                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }) { success, error in
                    DispatchQueue.main.async {
                        isSaving = false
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

struct ShareableCardImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct WeeklyShareActivitySheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
