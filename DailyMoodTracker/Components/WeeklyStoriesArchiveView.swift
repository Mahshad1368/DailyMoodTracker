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
    @State private var sortOrder: WeeklyStorySortOrder = .newest
    @State private var onlyWithReflection: Bool = false
    @State private var selectedYear: Int? = nil
    @State private var selectedMood: SpectrumMoodCategory? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var hasActiveFilters: Bool {
        onlyWithReflection || selectedYear != nil || selectedMood != nil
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

                if archiveStore.stories.isEmpty {
                    VStack(spacing: 16) {
                        MoodEmojiView(emoji: "🌿", style: .clay, size: 60)
                        Text(L10n.string("Your first weekly card will be waiting here soon."))
                            .font(AppFont.subheadline(design: .serif))
                            .foregroundColor(theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                    }
                } else {
                    let groups = archiveStore.groupedStories(
                        sortOrder: sortOrder,
                        reflectionOnly: onlyWithReflection,
                        year: selectedYear,
                        mood: selectedMood
                    )

                    VStack(spacing: 0) {
                        filterBar
                            .padding(.top, 8)
                            .padding(.bottom, 6)

                        if groups.isEmpty {
                            VStack(spacing: 14) {
                                Spacer()
                                Image(systemName: "line.3.horizontal.decrease.circle")
                                    .font(.system(size: 40, weight: .light))
                                    .foregroundColor(theme.textSecondary.opacity(0.65))
                                Text(L10n.string("No matching stories"))
                                    .font(AppFont.subheadline(design: .serif))
                                    .foregroundColor(theme.textSecondary)
                                    .multilineTextAlignment(.center)
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        clearFilters()
                                    }
                                } label: {
                                    Text(L10n.string("Clear Filters"))
                                        .font(AppFont.caption(weight: .semibold))
                                        .foregroundColor(themeManager.activeAccent(isDark: isDark).accessibleForeground)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(
                                            Capsule()
                                                .fill(themeManager.activeAccent(isDark: isDark))
                                        )
                                }
                                Spacer()
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.horizontal, 32)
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
                }
            }
            .navigationTitle(L10n.string("My Weeks"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !archiveStore.stories.isEmpty {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Menu {
                            ForEach(WeeklyStorySortOrder.allCases) { option in
                                Button {
                                    sortOrder = option
                                } label: {
                                    if sortOrder == option {
                                        Label(option.displayName, systemImage: "checkmark")
                                    } else {
                                        Text(option.displayName)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.arrow.down")
                                    .font(.system(size: 12, weight: .semibold))
                                Text(sortOrder.displayName)
                                    .font(AppFont.caption(weight: .semibold))
                            }
                            .foregroundColor(themeManager.activeAccent(isDark: isDark))
                        }
                    }
                }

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

    @ViewBuilder
    private var filterBar: some View {
        let accent = themeManager.activeAccent(isDark: isDark)
        let years = archiveStore.availableYears()
        let moods = archiveStore.availableMoods()

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        clearFilters()
                    }
                } label: {
                    filterChipLabel(
                        title: L10n.string("All"),
                        isActive: !hasActiveFilters,
                        accent: accent
                    )
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        onlyWithReflection.toggle()
                    }
                } label: {
                    filterChipLabel(
                        title: L10n.string("With Reflection"),
                        systemImage: "text.quote",
                        isActive: onlyWithReflection,
                        accent: accent
                    )
                }
                .buttonStyle(.plain)

                if !years.isEmpty {
                    Menu {
                        Button {
                            selectedYear = nil
                        } label: {
                            if selectedYear == nil {
                                Label(L10n.string("All Years"), systemImage: "checkmark")
                            } else {
                                Text(L10n.string("All Years"))
                            }
                        }

                        ForEach(years, id: \.self) { year in
                            Button {
                                selectedYear = year
                            } label: {
                                let label = AppLanguage.localizedYearString(year)
                                if selectedYear == year {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    } label: {
                        filterChipLabel(
                            title: selectedYear.map { AppLanguage.localizedYearString($0) } ?? L10n.string("Year"),
                            trailingChevron: true,
                            isActive: selectedYear != nil,
                            accent: accent
                        )
                    }
                }

                if !moods.isEmpty {
                    Menu {
                        Button {
                            selectedMood = nil
                        } label: {
                            if selectedMood == nil {
                                Label(L10n.string("All Moods"), systemImage: "checkmark")
                            } else {
                                Text(L10n.string("All Moods"))
                            }
                        }

                        ForEach(moods) { category in
                            Button {
                                selectedMood = category
                            } label: {
                                let label = "\(category.emoji) \(category.displayName)"
                                if selectedMood == category {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    } label: {
                        filterChipLabel(
                            title: selectedMood.map { "\($0.emoji) \($0.displayName)" } ?? L10n.string("Mood"),
                            trailingChevron: true,
                            isActive: selectedMood != nil,
                            accent: accent
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
        }
    }

    private func filterChipLabel(
        title: String,
        systemImage: String? = nil,
        trailingChevron: Bool = false,
        isActive: Bool,
        accent: Color
    ) -> some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(title)
                .font(AppFont.caption(weight: isActive ? .semibold : .medium))
            if trailingChevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
        }
        .foregroundColor(isActive ? accent.accessibleForeground : theme.textSecondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill(isActive ? accent : theme.textPrimary.opacity(isDark ? 0.08 : 0.05))
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    isActive ? Color.clear : theme.textPrimary.opacity(isDark ? 0.12 : 0.08),
                    lineWidth: 0.75
                )
        )
    }

    private func clearFilters() {
        onlyWithReflection = false
        selectedYear = nil
        selectedMood = nil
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
                .overlay(alignment: .topLeading) {
                    if let category = story.dominantCategory {
                        HStack(spacing: 4) {
                            MoodEmojiView(
                                emoji: story.dominantEmoji ?? category.emoji,
                                style: .clay,
                                size: 15
                            )
                            Text(category.displayName)
                                .font(AppFont.caption2(weight: .semibold))
                                .foregroundColor(theme.textPrimary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(.ultraThinMaterial)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(theme.textPrimary.opacity(isDark ? 0.14 : 0.08), lineWidth: 0.5)
                        )
                        .padding(8)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 4) {
                        Text("\(story.entryCount)")
                            .font(AppFont.caption2(weight: .semibold))
                            .foregroundColor(theme.textPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(.ultraThinMaterial)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(theme.textPrimary.opacity(isDark ? 0.14 : 0.08), lineWidth: 0.5)
                            )

                        if hasReflection {
                            Image(systemName: "text.quote")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(accent.accessibleForeground)
                                .padding(6)
                                .background(Circle().fill(accent.opacity(0.92)))
                        }
                    }
                    .padding(8)
                }
                .shadow(color: Color.black.opacity(isDark ? 0.25 : 0.07), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text(story.localizedInterval())
                        .font(AppFont.caption(weight: .medium))
                        .foregroundColor(theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(captionSummary)
                        .font(AppFont.caption2())
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var captionSummary: String {
        let checkInsText = story.entryCount == 1
            ? L10n.string("1 check-in")
            : L10n.format("%lld check-ins", story.entryCount)
        let daysText = story.distinctDaysCount == 1
            ? L10n.string("1 day")
            : L10n.format("%lld days", story.distinctDaysCount)
        return "\(checkInsText) · \(daysText)"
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
