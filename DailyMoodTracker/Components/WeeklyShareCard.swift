import Photos
import SwiftUI
import UIKit

enum WeeklyBackdrop {
    static let fallback = "memory_default_01"

    static func name(week: String, mood: SpectrumMoodCategory?, isPrivate: Bool,
                     available: (String) -> Bool = { UIImage(named: $0) != nil }) -> String {
        guard !isPrivate, let mood else { return fallback }
        // Keep the same photograph across launches, previews, exports and archived weeks.
        let index = week.utf8.reduce(0) { ($0 * 31 + Int($1)) % 3 }
        for offset in 0..<3 {
            let name = "memory_\(mood.rawValue)_0\((index + offset) % 3 + 1)"
            if available(name) { return name }
        }
        return fallback
    }
}

struct WeeklyPhotograph: View {
    let name: String

    var body: some View {
        Color(hex: "162323")
            .overlay {
                if let image = UIImage(named: name) {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipped()
            .overlay {
                LinearGradient(colors: [.black.opacity(0.52), .black.opacity(0.33),
                                        .black.opacity(0.16), .black.opacity(0.58)],
                               startPoint: .top, endPoint: .bottom)
            }
            .accessibilityHidden(true)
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
        calendar: Calendar = AppLanguage.currentCalendar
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

    private var privacyHeadline: String {
        if model.distinctDaysCount == 7 {
            return L10n.string("A moment for myself, every day.")
        }
        return L10n.string("Quiet moments of self-reflection.")
    }

    var body: some View {
        let photo = WeeklyBackdrop.name(week: model.weekIdentifier, mood: model.dominantCategory,
                                        isPrivate: isPrivacyMode)
        VStack(alignment: .leading, spacing: 18) {
            Text(model.formattedInterval)
                .font(AppFont.font(size: 16, weight: .medium))
            Text(isPrivacyMode ? privacyHeadline : model.headline)
                .font(AppFont.font(size: 37, weight: .medium, design: .serif))
                .lineSpacing(3)
                .lineLimit(6)
                .minimumScaleFactor(0.67)
                .multilineTextAlignment(.leading)
            Spacer()
            Rectangle().frame(height: 0.7).opacity(0.7)
            HStack {
                Text(verbatim: "MoodFlex")
                    .font(.system(size: 22, design: .serif))
                Spacer()
                if !isPrivacyMode {
                    Text(model.entryCount == 1 ? L10n.string("1 check-in") : L10n.format("%lld check-ins", model.entryCount))
                        .font(AppFont.caption(weight: .medium))
                }
            }
        }
        .foregroundStyle(Color(hex: "FFF5DF"))
        .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
        .padding(.horizontal, 26)
        .padding(.top, 62)
        .padding(.bottom, 50)
        .frame(width: 360, height: 640)
        .background { WeeklyPhotograph(name: photo) }
        .dynamicTypeSize(.large)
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
