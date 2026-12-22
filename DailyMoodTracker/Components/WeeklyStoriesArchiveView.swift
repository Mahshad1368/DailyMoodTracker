import Photos
import SwiftUI

struct WeeklyStoriesArchiveView: View {
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var archiveStore = WeeklyStoryArchiveStore.shared
    @ObservedObject private var themeManager = MoodThemeManager.shared

    @State private var detailStory: ArchivedWeeklyStory? = nil
    @State private var replayStory: ArchivedWeeklyStory? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var gridColumns: [GridItem] {
        if horizontalSizeClass == .regular {
            return [GridItem(.adaptive(minimum: 165, maximum: 220), spacing: 14)]
        }
        return [
            GridItem(.flexible(), spacing: 14),
            GridItem(.flexible(), spacing: 14)
        ]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                let groups = archiveStore.groupedStories()
                if groups.isEmpty {
                    VStack(spacing: 16) {
                        MoodEmojiView(emoji: "🌿", style: .clay, size: 60)
                        Text(L10n.string("Your first weekly card will be waiting here soon."))
                            .font(AppFont.subheadline(design: .serif))
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 24) {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: 12) {
                                    Text(group.title)
                                        .font(AppFont.subheadline(design: .serif))
                                        .fontWeight(.semibold)
                                        .foregroundColor(theme.textSecondary)
                                        .padding(.horizontal, 4)

                                    LazyVGrid(columns: gridColumns, spacing: 16) {
                                        ForEach(group.stories) { story in
                                            WeeklyGalleryPostcardCell(
                                                story: story,
                                                entries: dataManager.entries,
                                                hasReflection: archiveStore.hasReflection(for: story.id),
                                                isDark: isDark
                                            ) {
                                                detailStory = story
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
            .navigationTitle(L10n.string("My Weeks"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) { dismiss() }
                        .foregroundColor(themeManager.activeAccent(isDark: isDark))
                }
            }
            .onAppear {
                archiveStore.reconcile(with: dataManager.entries)
                archiveStore.backfillCompletedWeeks(from: dataManager.entries)
            }
            .sheet(item: $detailStory) { story in
                WeeklyArchiveDetailSheet(
                    story: story,
                    entries: dataManager.entries,
                    isDark: isDark,
                    onReplay: {
                        detailStory = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            replayStory = story
                        }
                    }
                )
            }
            .overlay {
                if let story = replayStory {
                    WeeklyStoryView(
                        entries: dataManager.entries,
                        isDark: isDark,
                        referenceDate: story.anchorDate,
                        shouldRecordInArchive: false,
                        onDismiss: { replayStory = nil },
                        onStartBreathing: { _ in replayStory = nil }
                    )
                }
            }
        }
    }
}

private struct WeeklyGalleryPostcardCell: View {
    let story: ArchivedWeeklyStory
    let entries: [MoodEntry]
    let hasReflection: Bool
    let isDark: Bool
    let onTap: () -> Void

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        let model = WeeklyShareCardModel.from(archivedStory: story, entries: entries)
        let accent = story.dominantCategory?.mutedAccentColor ?? Color(hex: "8EAD9C")

        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { geo in
                    let scale = geo.size.width / 360.0
                    WeeklyShareCardView(
                        model: model,
                        isPrivacyMode: false,
                        isDark: isDark
                    )
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.width * (640.0 / 360.0), alignment: .topLeading)
                }
                .aspectRatio(360.0 / 640.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(theme.textPrimary.opacity(isDark ? 0.12 : 0.08), lineWidth: 0.75)
                )
                .overlay(alignment: .topTrailing) {
                    if hasReflection {
                        Image(systemName: "text.quote")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(accent.accessibleForeground)
                            .padding(6)
                            .background(Circle().fill(accent.opacity(0.9)))
                            .padding(8)
                    }
                }
                .shadow(color: Color.black.opacity(isDark ? 0.25 : 0.07), radius: 8, x: 0, y: 4)

                Text(story.localizedInterval())
                    .font(AppFont.caption(weight: .medium))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct WeeklyArchiveDetailSheet: View {
    let story: ArchivedWeeklyStory
    let entries: [MoodEntry]
    let isDark: Bool
    let onReplay: () -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var archiveStore = WeeklyStoryArchiveStore.shared
    @State private var isPrivacyMode: Bool = false
    @State private var isSaving: Bool = false
    @State private var shareItem: ShareableCardImage? = nil
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showingAlert: Bool = false
    @State private var reflectionText: String = ""
    @State private var reflectionSavedFeedback: Bool = false

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var model: WeeklyShareCardModel {
        WeeklyShareCardModel.from(archivedStory: story, entries: entries)
    }

    private var accent: Color {
        model.dominantCategory?.mutedAccentColor ?? Color(hex: "7E947A")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        WeeklyShareCardView(
                            model: model,
                            isPrivacyMode: isPrivacyMode,
                            isDark: isDark
                        )
                        .scaleEffect(0.68)
                        .frame(width: 360 * 0.68, height: 640 * 0.68)
                        .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.10), radius: 16, x: 0, y: 8)

                        Button(action: onReplay) {
                            Label(L10n.string("Replay Weekly Story"), systemImage: "play.circle.fill")
                                .font(AppFont.subheadline(weight: .semibold))
                                .foregroundColor(accent.accessibleForeground)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(accent)
                                )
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
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(theme.textPrimary.opacity(0.05))
                        )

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
                                .foregroundColor(theme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(theme.textPrimary.opacity(0.08))
                                )
                            }
                            .disabled(isSaving)
                        }

                        if archiveStore.hasReflection(for: story.id) || !reflectionText.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(L10n.string("Private Reflection"), systemImage: "text.quote")
                                    .font(AppFont.caption(weight: .semibold))
                                    .foregroundColor(accent)

                                TextField(L10n.string("Write a brief note (optional)..."), text: $reflectionText, axis: .vertical)
                                    .lineLimit(2...5)
                                    .font(AppFont.subheadline())
                                    .foregroundColor(theme.textPrimary)
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(theme.textPrimary.opacity(0.06))
                                    )

                                HStack {
                                    if reflectionSavedFeedback {
                                        Label(L10n.string("Reflection saved"), systemImage: "checkmark.circle.fill")
                                            .font(AppFont.caption(weight: .medium))
                                            .foregroundColor(accent)
                                    }
                                    Spacer()
                                    Button(L10n.string("Save")) {
                                        archiveStore.saveReflection(reflectionText, for: story.id)
                                        reflectionSavedFeedback = true
                                    }
                                    .font(AppFont.caption(weight: .semibold))
                                    .foregroundColor(accent)
                                }
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(theme.textPrimary.opacity(0.04))
                            )
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(story.localizedInterval())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) { dismiss() }
                        .foregroundColor(accent)
                }
            }
            .onAppear {
                reflectionText = archiveStore.reflectionText(for: story.id)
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
