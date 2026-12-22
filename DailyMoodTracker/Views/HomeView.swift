//
//  HomeView.swift
//  DailyMoodTracker
//
//  Main screen for logging mood entries - Redesigned with modern UI
//

import SwiftUI
import AVFoundation
import os

struct HomeView: View {
    @EnvironmentObject var dataManager: DataManager
    @ObservedObject private var spectrum = MoodSpectrumManager.shared
    @AppStorage("userName") private var userName: String = "User"
    @AppStorage("darkModeEnabled") private var isDarkMode: Bool = true
    @State private var selectedMood: MoodType?
    @State private var selectedSpectrumMood: SpectrumMood?
    @State private var showingSpectrumCustomizer = false
    @State private var showingWheelSoundSheet = false
    @AppStorage(GearWheelFeedbackEngine.soundStyleKey) private var wheelSoundStyleRaw: String = WheelGearSoundStyle.bubble.rawValue
    @AppStorage(AppLanguage.storageKey) private var appLanguageRaw: String = AppLanguage.defaultCode
    @State private var editingCustomEmoji: String? = nil
    @State private var showingDetailsSheet = false
    @State private var showingMoreMoodsSheet = false
    @State private var customEmoji: String?
    @State private var savedCustomEmojis: [String] = {
        if CommandLine.arguments.contains("-resetCustomEmojis") {
            UserDefaults.standard.removeObject(forKey: "savedCustomEmojis")
            return []
        }
        return UserDefaults.standard.stringArray(forKey: "savedCustomEmojis") ?? []
    }()
    @State private var customEmojiOffsets: [String: CGSize] = HomeView.loadCustomEmojiOffsets()
    @AppStorage("goldRewardThemeEnabled") private var goldRewardThemeEnabled: Bool = false
    @State private var showingEmojiPicker = false
    @State private var isFloatingEmojis = false
    @State private var selectedTags: [MoodTag] = []
    @State private var note: String = ""
    @State private var showingToast = false
    @State private var justSaved = false
    @FocusState private var isNoteFieldFocused: Bool

    // Profile picture
    @State private var profilePictureData: Data? = UserDefaults.standard.data(forKey: "profilePicture")

    // Photo picker - Action sheet with camera OR gallery
    @State private var showingPhotoOptions = false
    @State private var showingCamera = false
    @State private var showingGallery = false
    @State private var selectedPhotoData: Data?

    // Voice recording
    @State private var audioRecorder: AVAudioRecorder?
    @State private var isRecording = false
    @State private var recordedAudioData: Data?
    @State private var audioDuration: TimeInterval = 0
    @State private var recordingTimer: Timer?

    // Current date for time-based gradient
    @State private var currentDate = Date()

    // Flying emoji animation states
    @State private var isAnimatingMood = false
    @State private var flyingEmoji: String = ""
    @State private var emojiYOffset: CGFloat = 0
    @State private var emojiOpacity: Double = 0
    @State private var newEntryID: UUID?

    // Selected entry for detail view
    @State private var selectedEntry: MoodEntry?
    @State private var showingExpandedTimeline = false
    @State private var topTimelineIndex: Int = 0
    @State private var cardSwipeOffset: CGFloat = 0
    @State private var showingReliefSheet = false
    @State private var reliefMood: MoodType = .sad
    @State private var showingPlantSheet = false
    @State private var showingWeeklyStory = false
    @State private var pulseWeeklyBanner = false
    @State private var dismissedWeeklyBannerInDebug = false
    @AppStorage("lastWatchedWeeklyStoryWeek") private var lastWatchedWeeklyStoryWeek: String = ""
    @AppStorage(OnThisDayEngine.enabledKey) private var onThisDayEnabled: Bool = true
    @AppStorage(OnThisDayEngine.dismissedDateKey) private var onThisDayDismissedDate: String = ""
    @State private var showingOnThisDay = false
    @State private var onThisDayRefreshToken = 0
    @State private var debugStreakOverride: Int? = nil

    // Computed property for today's entries
    private var todayEntries: [MoodEntry] {
        dataManager.getEntriesToday()
    }

    // Dynamic theme colors
    private var theme: ThemeColors {
        isDarkMode ? Color.darkTheme : Color.lightTheme
    }

    private var activeSpectrumColor: Color? {
        if let sm = selectedSpectrumMood {
            return spectrum.color(for: sm)
        }
        if let ce = customEmoji {
            return Color(hex: spectrum.profile(forCustomEmoji: ce).colorHex)
        }
        if let m = selectedMood {
            switch m {
            case .happy: return spectrum.color(for: .happy)
            case .neutral: return spectrum.color(for: .neutral)
            case .sad: return spectrum.color(for: .sad)
            case .angry: return spectrum.color(for: .angry)
            case .sleepy: return spectrum.color(for: .tired)
            }
        }
        return nil
    }

    private var allSelectorItems: [MoodSelectorItem] {
        // 5 core moods are always preserved in place; the 3 extra moods are replaced from the end as custom emojis are added
        let lockedCoreMoods: [SpectrumMood] = [.happy, .neutral, .sad, .angry, .tired]
        let replaceableExtraMoods: [SpectrumMood] = [.amazing, .calm, .anxious]

        var seenEmojis = Set(lockedCoreMoods.map { $0.emoji })
        var items: [MoodSelectorItem] = lockedCoreMoods.map { sm in
            MoodSelectorItem(
                id: sm.rawValue,
                emoji: sm.emoji,
                displayName: sm.name,
                accentColor: spectrum.color(for: sm),
                isCustom: false
            )
        }

        let uniqueCustom = savedCustomEmojis.filter { seenEmojis.insert($0).inserted }
        let remainingExtraCount = max(0, replaceableExtraMoods.count - uniqueCustom.count)
        for sm in replaceableExtraMoods.prefix(remainingExtraCount) where seenEmojis.insert(sm.emoji).inserted {
            items.append(
                MoodSelectorItem(
                    id: sm.rawValue,
                    emoji: sm.emoji,
                    displayName: sm.name,
                    accentColor: spectrum.color(for: sm),
                    isCustom: false
                )
            )
        }

        for emoji in uniqueCustom {
            let profile = spectrum.profile(forCustomEmoji: emoji)
            items.append(
                MoodSelectorItem(
                    id: emoji,
                    emoji: emoji,
                    displayName: profile.name.isEmpty ? nil : profile.name,
                    accentColor: Color(hex: profile.colorHex),
                    isCustom: true
                )
            )
        }
        return items
    }

    private var weeklyBannerColors: [Color] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let recent = dataManager.entries.filter { $0.date >= cutoff }
        var unique: [Color] = []
        for e in recent {
            let c = spectrum.color(for: e)
            if !unique.contains(where: { $0.description == c.description }) {
                unique.append(c)
            }
        }
        if unique.count < 2 {
            return [Color(hex: "F2C14E"), Color(hex: "5EB892"), Color(hex: "9B6FC7"), Color(hex: "F08A65")]
        }
        return unique
    }

    private var detailsSummaryText: String? {
        var parts: [String] = []
        if !selectedTags.isEmpty {
            if selectedTags.count <= 2 {
                parts.append(selectedTags.map(\.name).joined(separator: " · "))
            } else {
                parts.append(L10n.string("\(selectedTags.count) activities"))
            }
        }
        if selectedPhotoData != nil {
            parts.append(L10n.string("1 photo"))
        }
        if recordedAudioData != nil {
            parts.append(L10n.string("Voice"))
        }
        if !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(L10n.string("Note"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var greetingTitle: String {
        let trimmed = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.caseInsensitiveCompare("User") == .orderedSame {
            return currentDate.greeting
        }
        return "\(currentDate.greeting), \(trimmed)"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // Dynamic Mood-Tinted Editorial Background (soft Eucalyptus tint when idle so Home stays warm & alive)
                MoodSpectrumBackground(
                    backgroundColor: spectrum.activeBackgroundColor(isDark: isDarkMode),
                    accentTint: activeSpectrumColor ?? Color(hex: "8EAD9C").opacity(0.55),
                    isDark: isDarkMode
                )

                GeometryReader { screenGeo in
                    let availH = screenGeo.size.height
                    let isCompact = availH < 670
                    let wheelMaxH: CGFloat = isCompact ? 265 : 320

                    VStack(spacing: 0) {
                    // Top Navigation Bar - Greeting + Smart Icon
                    HStack(alignment: .top, spacing: 16) {
                        // Personalized Greeting - Left side
                        VStack(alignment: .leading, spacing: 4) {
                            // Greeting (hides generic "User" fallback)
                            Text(greetingTitle)
                                .font(.moodDisplay(size: 22, weight: .semibold))
                                .foregroundColor(theme.textPrimary)

                            // Date + Mood Plant Companion Pill
                            HStack(spacing: 8) {
                                Text(currentDate.friendlyDateString)
                                    .font(AppFont.subheadline(design: .rounded))
                                    .foregroundColor(theme.textSecondary)

                                Text("•")
                                    .foregroundColor(theme.textSecondary.opacity(0.6))

                                Button(action: { showingPlantSheet = true }) {
                                    HStack(spacing: 4) {
                                        Text(moodPlantStage.emoji)
                                            .font(.system(size: 13))
                                        Text("\(effectiveStreak)d")
                                            .font(AppFont.caption2(design: .rounded))
                                            .fontWeight(.bold)
                                            .foregroundColor(effectiveStreak >= 21 ? Color(hex: "F2A65A") : theme.accent)
                                        if effectiveStreak >= 21 {
                                            Text("✨")
                                                .font(.system(size: 11))
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        Capsule()
                                            .fill((effectiveStreak >= 21 ? Color(hex: "F2A65A") : theme.accent).opacity(0.18))
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(effectiveStreak >= 21 ? Color(hex: "F2A65A").opacity(0.6) : Color.clear, lineWidth: 1)
                                    )
                                }
                            }
                        }

                        Spacer()

                        // Smart Icons: Language Segmented Pill + Wheel Sound + Settings gear OR Profile photo (top-right)
                        HStack(spacing: 6) {
                            languageSegmentedPill

                            Button {
                                showingWheelSoundSheet = true
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(isDarkMode ? theme.accent : theme.textPrimary.opacity(0.85))
                                    .frame(width: 30, height: 30)
                                    .background(
                                        Circle()
                                            .fill(isDarkMode ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                    )
                            }
                            .accessibilityLabel("Wheel Sound")

                            NavigationLink(destination: SettingsView()) {
                                if let profilePictureData = profilePictureData,
                                   let uiImage = UIImage(data: profilePictureData) {
                                    // User has profile photo - show it
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 40, height: 40)
                                        .clipShape(Circle())
                                        .overlay(
                                            Circle()
                                                .stroke(theme.accent.opacity(0.5), lineWidth: 2)
                                        )
                                        .shadow(color: theme.accent.opacity(0.3), radius: 4, x: 0, y: 2)
                                } else {
                                    // No profile photo - show settings gear
                                    Image(systemName: "gearshape.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(isDarkMode ? theme.accent : theme.textPrimary.opacity(0.9))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 6)
                    .padding(.bottom, 6)

                VStack(spacing: isCompact ? 4 : 6) {

                        // Top Story / On This Day Banner Area (compact, never shrinks wheelMaxH)
                        if shouldShowWeeklyBanner && shouldShowOnThisDayPill {
                            HStack(spacing: 8) {
                                weeklyStoryBannerView(compact: true)
                                onThisDayPillView
                            }
                            .padding(.horizontal, 20)
                            .layoutPriority(-1)
                            .padding(.top, 2)
                        } else if shouldShowWeeklyBanner {
                            weeklyStoryBannerView(compact: false)
                                .padding(.horizontal, 20)
                                .layoutPriority(-1)
                                .padding(.top, 2)
                        } else if shouldShowOnThisDayPill {
                            onThisDayPillView
                                .padding(.horizontal, 20)
                                .layoutPriority(-1)
                                .padding(.top, 2)
                        }

                        Spacer(minLength: 4)

                        // Question + combined Add Mood icon (close to emojis, classic primary/secondary text)
                        HStack(spacing: 8) {
                            Text("How are you feeling?")
                                .font(.moodDisplay(size: 22, weight: .medium))
                                .foregroundColor(theme.textPrimary)
                                .multilineTextAlignment(.center)

                            Button(action: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                showingEmojiPicker = true
                            }) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: "face.smiling")
                                        .font(.system(size: 20, weight: .regular))
                                        .foregroundColor(theme.textSecondary)
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(theme.textSecondary)
                                        .background(
                                            Circle()
                                                .fill(spectrum.activeBackgroundColor(isDark: isDarkMode))
                                                .padding(-1)
                                        )
                                        .offset(x: 4, y: -3)
                                }
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add custom emoji")
                        }
                        .padding(.bottom, 0)

                        // Adaptive Polar Circular Selector + Central Morphing Ceramic Object
                        let activeShape: MoodShapeType = {
                            if let sm = selectedSpectrumMood { return sm.shapeType }
                            if let ce = customEmoji { return spectrum.profile(forCustomEmoji: ce).shapeType }
                            return .idleCircle
                        }()
                        let activeName: String? = {
                            if let sm = selectedSpectrumMood { return sm.name }
                            if let ce = customEmoji {
                                let n = spectrum.profile(forCustomEmoji: ce).name
                                return n.isEmpty ? nil : n
                            }
                            return selectedMood?.name
                        }()
                        let activeEmoji: String? = customEmoji ?? selectedSpectrumMood?.emoji ?? selectedMood?.emoji
                        let activeId: String? = selectedSpectrumMood?.rawValue ?? customEmoji

                        AdaptiveCircularMoodSelector(
                            items: allSelectorItems,
                            selectedId: activeId,
                            isDark: isDarkMode,
                            ringHeight: wheelMaxH,
                            centerContent: { objectSize in
                                AnimatedMoodObjectView(
                                    shapeType: activeShape,
                                    color: activeSpectrumColor ?? Color(hex: "8EAD9C").opacity(isDarkMode ? 0.78 : 0.85),
                                    emoji: activeEmoji,
                                    moodName: activeName,
                                    isDark: isDarkMode,
                                    size: objectSize
                                )
                            },
                            onSelect: { item in
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                withAnimation(.easeInOut(duration: 0.5)) {
                                    if let sm = SpectrumMood(rawValue: item.id) {
                                        selectedSpectrumMood = sm
                                        selectedMood = sm.mappedMoodType
                                        customEmoji = sm.storageCustomEmoji
                                        spectrum.selectedMoodId = sm.rawValue
                                    } else {
                                        let profile = spectrum.profile(forCustomEmoji: item.emoji)
                                        selectedSpectrumMood = nil
                                        customEmoji = item.emoji
                                        selectedMood = profile.baseMood
                                        spectrum.selectedMoodId = item.emoji
                                    }
                                }
                            },
                            onEditCustom: { emoji in
                                editingCustomEmoji = emoji
                            },
                            onRemoveCustom: { emoji in
                                removeCustomEmoji(emoji)
                            }
                        )
                        .padding(.horizontal, 20)
                        .layoutPriority(-1)

                        // Action row below wheel: + Add details (bold crystal pill)
                        Button(action: {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showingDetailsSheet = true
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: detailsSummaryText == nil ? "plus" : "slider.horizontal.3")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(detailsSummaryText ?? L10n.string("Add details"))
                                    .font(AppFont.font(size: 15, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(theme.textPrimary)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(
                                ZStack {
                                    Capsule()
                                        .fill((isDarkMode ? Color(hex: "36423B") : Color(hex: "EAE6DD")).opacity(0.92))
                                    Capsule()
                                        .fill(LinearGradient(colors: [Color.white.opacity(isDarkMode ? 0.22 : 0.55), Color.clear], startPoint: .top, endPoint: .center))
                                    Capsule()
                                        .stroke(Color.white.opacity(isDarkMode ? 0.28 : 0.72), lineWidth: 1.1)
                                }
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)

                        Spacer(minLength: 4)

                        // Primary Save Button (50pt height, 16pt radius, 17pt semibold, clean disabled state)
                        let buttonBg = activeSpectrumColor ?? (isDarkMode ? Color(hex: "B6C7AD") : Color(hex: "394D43"))
                        GlowingButton(
                            title: justSaved ? L10n.string("✓ Saved") : L10n.string("Save"),
                            action: logMood,
                            isEnabled: selectedMood != nil,
                            colors: [buttonBg, buttonBg],
                            textColor: buttonBg.accessibleForeground,
                            disabledBackground: isDarkMode ? Color(hex: "303B34") : Color(hex: "DCE2DB"),
                            disabledTextColor: isDarkMode ? Color(hex: "A9B2AB") : Color(hex: "556B5F")
                        )
                        .padding(.horizontal, 22)
                        .padding(.top, 6)

                        // Always-Stacked Matte Frosted-Glass Today's Timeline Deck
                        if !todayEntries.isEmpty {
                            let stack = stackedTodayEntries
                            ZStack(alignment: .top) {
                                ForEach(Array(stack.prefix(3).enumerated().reversed()), id: \.element.id) { depth, entry in
                                    Button(action: { showingExpandedTimeline = true }) {
                                        HStack(spacing: 10) {
                                            Text(entry.displayEmoji)
                                                .font(.system(size: 20))
                                            Text(L10n.string("Today's Timeline"))
                                                .font(AppFont.font(size: 15, weight: .medium, design: .serif))
                                                .foregroundColor(theme.textPrimary)
                                            Spacer()
                                            Text(todayEntries.count == 1 ? L10n.string("\(todayEntries.count) entry") : L10n.string("\(todayEntries.count) entries"))
                                                .font(AppFont.font(size: 12))
                                                .foregroundColor(theme.textSecondary)
                                            Image(systemName: "chevron.forward")
                                                .font(.caption2.bold())
                                                .foregroundColor(theme.textSecondary)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 11)
                                        .background(
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 15)
                                                    .fill(.ultraThinMaterial)
                                                RoundedRectangle(cornerRadius: 15)
                                                    .fill((isDarkMode ? Color(hex: "242B27") : Color(hex: "FFFDF9")).opacity(0.62))
                                                RoundedRectangle(cornerRadius: 15)
                                                    .fill(
                                                        LinearGradient(
                                                            colors: [Color.white.opacity(isDarkMode ? 0.14 : 0.45), Color.clear],
                                                            startPoint: .top,
                                                            endPoint: .center
                                                        )
                                                    )
                                                RoundedRectangle(cornerRadius: 15)
                                                    .stroke(Color.white.opacity(isDarkMode ? 0.16 : 0.60), lineWidth: 1)
                                            }
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.horizontal, 22)
                                    .scaleEffect(1.0 - CGFloat(depth) * 0.035, anchor: .bottom)
                                    .offset(y: CGFloat(depth) * 5)
                                    .opacity(depth == 0 ? 1.0 : (depth == 1 ? 0.85 : 0.65))
                                    .zIndex(Double(10 - depth))
                                    .allowsHitTesting(depth == 0)
                                }
                            }
                            .padding(.top, 10)
                            .padding(.bottom, CGFloat(min(max(stack.count - 1, 0), 2)) * 5)
                        }

                        Spacer(minLength: 14)
                    }
                    .padding(.bottom, 20)
                    .frame(width: screenGeo.size.width, height: availH)
                    .ignoresSafeArea(.keyboard)
                }

                // Flying emoji overlay
                if isAnimatingMood {
                    VStack {
                        Text(flyingEmoji)
                            .font(.system(size: 60))
                            .offset(y: emojiYOffset)
                            .opacity(emojiOpacity)
                            .shadow(color: Color.black.opacity(0.3), radius: 10, x: 0, y: 5)

                        Spacer()
                    }
                    .allowsHitTesting(false)
                }
            }
            .blur(radius: showingReliefSheet ? 8 : 0)
            .animation(.easeInOut(duration: 0.35), value: showingReliefSheet)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isNoteFieldFocused = false
                    }
                }
            }
            .sheet(isPresented: $showingExpandedTimeline) {
                ExpandedTodayTimelineSheet(
                    entries: todayEntries,
                    isDark: isDarkMode,
                    onSelectEntry: { entry in
                        showingExpandedTimeline = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            selectedEntry = entry
                        }
                    }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingOnThisDay) {
                OnThisDayView(
                    memories: onThisDayMemories,
                    isDark: isDarkMode,
                    onDismissForToday: {
                        OnThisDayEngine.dismissForToday()
                        onThisDayRefreshToken += 1
                    },
                    onHideMemory: { id in
                        OnThisDayEngine.hideMemory(id: id)
                        onThisDayRefreshToken += 1
                    }
                )
                .environmentObject(dataManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $selectedEntry) { entry in
                // Show entry detail sheet (same as calendar day view)
                EntryDetailSheet(
                    entry: entry,
                    isDark: isDarkMode,
                    onDelete: {
                        dataManager.deleteEntry(entry)
                        selectedEntry = nil
                    }
                )
                .environmentObject(dataManager)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .toast(
                isShowing: $showingToast,
                message: "Mood saved!",
                icon: "checkmark.circle.fill",
                duration: 2.0
            )
            .confirmationDialog("Add Photo or GIF", isPresented: $showingPhotoOptions, titleVisibility: .visible) {
                Button("📷 Take Photo") {
                    showingCamera = true
                }
                Button("🖼️ Photo or GIF from Gallery") {
                    showingGallery = true
                }
                Button("Cancel", role: .cancel) { }
            }
            .sheet(isPresented: $showingCamera) {
                CameraView(selectedImageData: $selectedPhotoData)
            }
            .sheet(isPresented: $showingEmojiPicker) {
                CustomEmojiPickerSheet(
                    isDark: isDarkMode,
                    savedEmojis: savedCustomEmojis,
                    onSelect: { emoji in
                        addCustomEmoji(emoji)
                        showingEmojiPicker = false
                        selectedSpectrumMood = nil
                        customEmoji = emoji
                        if selectedMood == nil {
                            selectedMood = .neutral
                        }
                        spectrum.selectedMoodId = emoji
                    },
                    onDelete: { emoji in
                        removeCustomEmoji(emoji)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingReliefSheet) {
                InstantReliefSheet(
                    mood: reliefMood,
                    isDark: isDarkMode,
                    onSaveGratitude: { note in
                        dataManager.addEntry(mood: .happy, customEmoji: "🙏", spectrumMood: SpectrumMoodCategory.happy.rawValue, note: note, tags: [.relax])
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .modifier(SheetCornerRadiusModifier(radius: 28))
            }
            .sheet(isPresented: $showingPlantSheet) {
                MoodPlantGardenSheet(
                    currentStreak: effectiveStreak,
                    isDark: isDarkMode,
                    debugStreakOverride: $debugStreakOverride
                )
                .environmentObject(dataManager)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingGallery) {
                PhotoPickerView(selectedImageData: $selectedPhotoData)
            }
            .sheet(isPresented: $showingSpectrumCustomizer) {
                MoodSpectrumCustomizerSheet(isDark: isDarkMode)
            }
            .sheet(isPresented: $showingMoreMoodsSheet) {
                MoodOverflowPickerSheet(
                    items: allSelectorItems,
                    selectedId: selectedSpectrumMood?.rawValue ?? customEmoji,
                    isDark: isDarkMode,
                    onSelect: { item in
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.5)) {
                            if let sm = SpectrumMood(rawValue: item.id) {
                                selectedSpectrumMood = sm
                                selectedMood = sm.mappedMoodType
                                customEmoji = sm.storageCustomEmoji
                                spectrum.selectedMoodId = sm.rawValue
                            } else {
                                selectedSpectrumMood = nil
                                customEmoji = item.emoji
                                if selectedMood == nil {
                                    selectedMood = .neutral
                                }
                                spectrum.selectedMoodId = item.emoji
                            }
                        }
                    },
                    onEditCustom: { emoji in
                        showingMoreMoodsSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            editingCustomEmoji = emoji
                        }
                    },
                    onRemoveCustom: { emoji in
                        removeCustomEmoji(emoji)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingWheelSoundSheet) {
                WheelSoundQuickTesterSheet(
                    isDark: isDarkMode,
                    theme: theme,
                    wheelSoundStyleRaw: $wheelSoundStyleRaw,
                    onDismiss: { showingWheelSoundSheet = false }
                )
                .presentationDetents([.height(270)])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingDetailsSheet) {
                AddDetailsSheet(
                    isDark: isDarkMode,
                    selectedTags: $selectedTags,
                    note: $note,
                    selectedPhotoData: $selectedPhotoData,
                    recordedAudioData: $recordedAudioData,
                    audioDuration: $audioDuration,
                    isRecording: $isRecording,
                    onToggleRecording: toggleRecording,
                    onShowPhotoOptions: {},
                    formatDuration: formatDuration
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: Binding(
                get: { editingCustomEmoji.map { EditableEmojiID(id: $0) } },
                set: { editingCustomEmoji = $0?.id }
            )) { item in
                CustomMoodEditorView(emoji: item.id, isDark: isDarkMode) { profile in
                    customEmoji = profile.emoji
                    selectedSpectrumMood = nil
                    if selectedMood == nil {
                        selectedMood = .neutral
                    }
                    spectrum.selectedMoodId = profile.emoji
                }
            }
            }
            .onAppear {
                // Update current date when view appears
                currentDate = Date()
                setupAudioSession()
                NotificationManager.shared.updateRecentCustomEmojis(from: dataManager.entries)
            }
            .onChange(of: dataManager.entries.count) { _ in
                NotificationManager.shared.updateRecentCustomEmojis(from: dataManager.entries)
                // Refresh profile picture in case it was updated in Settings
                profilePictureData = UserDefaults.standard.data(forKey: "profilePicture")
            }
        }
        .overlay {
            if showingWeeklyStory {
                WeeklyStoryView(
                    entries: dataManager.entries,
                    isDark: isDarkMode,
                    onDismiss: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            showingWeeklyStory = false
                        }
                    },
                    onStartBreathing: { mood in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            showingWeeklyStory = false
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            reliefMood = mood
                            showingReliefSheet = true
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
    }

    // MARK: - Subviews

    private var languageSegmentedPill: some View {
        HStack(spacing: 2) {
            ForEach([AppLanguage.fa, .en, .de]) { lang in
                let isSelected = (AppLanguage(rawValue: appLanguageRaw) ?? .en) == lang
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        appLanguageRaw = lang.rawValue
                    }
                } label: {
                    Text(lang.shortCode.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(isSelected ? theme.accent.accessibleForeground : theme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(isSelected ? theme.accent : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.displayName)
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(isDarkMode ? Color.white.opacity(0.05) : Color.black.opacity(0.04))
                .overlay(
                    Capsule()
                        .stroke(theme.textSecondary.opacity(0.24), lineWidth: 1)
                )
        )
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.string("Language"))
    }

    private var attachmentButtonsView: some View {
        HStack(spacing: 15) {
            photoPickerButton
            voiceRecordingButton
        }
    }

    private var photoPickerButton: some View {
        Button(action: {
            showingPhotoOptions = true
        }) {
            Image(systemName: selectedPhotoData != nil ? "camera.fill" : "camera")
                .font(.system(size: 22))
                .foregroundColor(selectedPhotoData != nil ? theme.accent : theme.textSecondary)
                .frame(width: 50, height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(selectedPhotoData != nil ? theme.accent.opacity(0.2) : (isDarkMode ? Color.black : Color.white).opacity(0.2))
                )
        }
    }

    private var voiceRecordingButton: some View {
        Button(action: toggleRecording) {
            ZStack {
                Image(systemName: voiceMicIcon)
                    .font(.system(size: 22))
                    .foregroundColor(voiceMicColor)
                    .frame(width: 50, height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(voiceButtonBackground)
                    )

                // Show recording duration as overlay badge when recording
                if isRecording {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text(formatDuration(audioDuration))
                                .font(AppFont.font(size: 9, design: .rounded).monospacedDigit())
                                .foregroundColor(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule()
                                        .fill(Color.red)
                                )
                                .offset(x: 8, y: 8)
                        }
                    }
                    .frame(width: 50, height: 50)
                }
            }
        }
    }

    // Voice button computed properties
    private var voiceMicIcon: String {
        if isRecording {
            return "mic.fill"
        } else if recordedAudioData != nil {
            return "mic.fill"
        } else {
            return "mic"
        }
    }

    private var voiceMicColor: Color {
        if isRecording {
            return .red
        } else if recordedAudioData != nil {
            return theme.accent
        } else {
            return theme.textSecondary
        }
    }

    private var voiceButtonText: String {
        if isRecording {
            return formatDuration(audioDuration)
        } else if recordedAudioData != nil {
            return "Audio Added"
        } else {
            return "Add Voice"
        }
    }

    private var voiceTextColor: Color {
        if isRecording {
            return .red
        } else if recordedAudioData != nil {
            return theme.accent
        } else {
            return theme.textSecondary
        }
    }

    private var voiceButtonBackground: Color {
        if isRecording {
            return Color.red.opacity(0.2)
        } else if recordedAudioData != nil {
            return theme.accent.opacity(0.2)
        } else {
            return (isDarkMode ? Color.black : Color.white).opacity(0.2)
        }
    }

    // MARK: - Functions

    private var stackedTodayEntries: [MoodEntry] {
        let count = todayEntries.count
        guard count > 1 else { return todayEntries }
        let start = ((topTimelineIndex % count) + count) % count
        return Array(todayEntries[start...]) + Array(todayEntries[..<start])
    }

    private func cycleTimeline(by delta: Int) {
        let count = todayEntries.count
        guard count > 1 else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
            cardSwipeOffset = 0
            topTimelineIndex = ((topTimelineIndex + delta) % count + count) % count
        }
    }

    private var currentWeekIdentifier: String {
        let cal = Calendar.current
        let week = cal.component(.weekOfYear, from: Date())
        let year = cal.component(.yearForWeekOfYear, from: Date())
        return "\(year)-W\(week)"
    }

    private var shouldShowWeeklyBanner: Bool {
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let hasWeeklyEntries = dataManager.entries.contains { $0.date >= sevenDaysAgo }
        guard hasWeeklyEntries else { return false }
        #if DEBUG
        return !dismissedWeeklyBannerInDebug
        #else
        let weekday = Calendar.current.component(.weekday, from: Date())
        let isWeekendOrEndOfWeek = (weekday == 1 || weekday == 6 || weekday == 7)
        return isWeekendOrEndOfWeek && lastWatchedWeeklyStoryWeek != currentWeekIdentifier
        #endif
    }

    private func markWeeklyStoryWatched() {
        lastWatchedWeeklyStoryWeek = currentWeekIdentifier
    }

    private var onThisDayMemories: [OnThisDayMemory] {
        _ = onThisDayRefreshToken
        guard onThisDayEnabled else { return [] }
        guard onThisDayDismissedDate != OnThisDayEngine.dayStamp(for: Date()) else { return [] }
        return OnThisDayEngine.memories(from: dataManager.entries)
    }

    private var shouldShowOnThisDayPill: Bool {
        !onThisDayMemories.isEmpty
    }

    @ViewBuilder
    private func weeklyStoryBannerView(compact: Bool) -> some View {
        let bannerColors = weeklyBannerColors
        Button(action: {
            markWeeklyStoryWatched()
            showingWeeklyStory = true
        }) {
            HStack(spacing: compact ? 6 : 10) {
                Text("✨")
                    .font(.system(size: compact ? 15 : 18))
                Text(L10n.string("Your Weekly Story"))
                    .font(AppFont.font(size: compact ? 13 : 15, weight: .semibold, design: .serif))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if !compact {
                    Text(L10n.string("Watch"))
                        .font(AppFont.font(size: 12, weight: .semibold))
                        .foregroundColor((bannerColors.first ?? theme.accent).accessibleForeground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            ZStack {
                                Capsule().fill(bannerColors.first ?? theme.accent)
                                Capsule().fill(LinearGradient(colors: [Color.white.opacity(0.28), Color.clear], startPoint: .top, endPoint: .center))
                            }
                        )
                }

                Button(action: {
                    dismissedWeeklyBannerInDebug = true
                    markWeeklyStoryWatched()
                }) {
                    Image(systemName: "xmark")
                        .font(.caption2.bold())
                        .foregroundColor(theme.textSecondary)
                        .padding(4)
                }
            }
            .padding(.horizontal, compact ? 10 : 14)
            .padding(.vertical, compact ? 8 : 10)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 15)
                        .fill(isDarkMode ? Color(hex: "2D3631") : Color(hex: "FFFDF9"))
                    RoundedRectangle(cornerRadius: 15)
                        .fill(
                            LinearGradient(
                                colors: bannerColors.map { $0.opacity(isDarkMode ? 0.14 : 0.12) },
                                startPoint: pulseWeeklyBanner ? .topLeading : .bottomTrailing,
                                endPoint: pulseWeeklyBanner ? .bottomTrailing : .topLeading
                            )
                        )
                    RoundedRectangle(cornerRadius: 15)
                        .stroke(
                            LinearGradient(
                                colors: bannerColors.map { $0.opacity(0.75) },
                                startPoint: pulseWeeklyBanner ? .leading : .trailing,
                                endPoint: pulseWeeklyBanner ? .trailing : .leading
                            ),
                            lineWidth: 1.8
                        )
                }
            )
            .scaleEffect(pulseWeeklyBanner ? 1.022 : 0.992)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulseWeeklyBanner = true
            }
        }
    }

    private var onThisDayPillView: some View {
        Button {
            showingOnThisDay = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(theme.accent)
                Text(L10n.string("On This Day"))
                    .font(AppFont.font(size: 12, weight: .semibold, design: .serif))
                    .foregroundColor(theme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(isDarkMode ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                    .overlay(
                        Capsule()
                            .strokeBorder(theme.accent.opacity(0.35), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var effectiveStreak: Int {
        debugStreakOverride ?? dataManager.currentStreak
    }

    private var moodPlantStage: (emoji: String, title: String) {
        let streak = effectiveStreak
        if dataManager.entries.isEmpty && debugStreakOverride == nil { return ("🌱", "Seed") }
        switch streak {
        case 0...1: return ("🌱", "Seedling")
        case 2...4: return ("🌿", "Sprout")
        case 5...9: return ("🪴", "Growing")
        case 10...20: return ("🌷", "Blooming")
        default: return ("🌳", "Radiant")
        }
    }

    private func spectrumOrbOffset(for index: Int) -> CGSize {
        let offsets: [CGSize] = [
            CGSize(width: -102, height: -52), // Amazing
            CGSize(width: -36,  height: -74), // Happy
            CGSize(width: 42,   height: -74), // Calm
            CGSize(width: 106,  height: -48), // Neutral
            CGSize(width: 112,  height: 16),  // Sad
            CGSize(width: 68,   height: 68),  // Anxious
            CGSize(width: -66,  height: 68),  // Angry
            CGSize(width: -112, height: 14)   // Tired
        ]
        return offsets[index % offsets.count]
    }

    private func defaultMoodOffset(for index: Int) -> CGSize {
        let offsets: [CGSize] = [
            CGSize(width: -95, height: -34), // happy
            CGSize(width: 0, height: -44),   // neutral
            CGSize(width: 92, height: -28),  // sad
            CGSize(width: -58, height: 34),  // angry
            CGSize(width: 52, height: 34)    // sleepy
        ]
        return offsets[index % offsets.count]
    }

    private static func clampOutsideOrb(_ offset: CGSize, minRadius: CGFloat = 76) -> CGSize {
        var x = min(max(offset.width, -134), 134)
        var y = min(max(offset.height, -80), 80)
        let dist = hypot(x, y)
        if dist < minRadius {
            if dist < 1 {
                y = -minRadius
            } else {
                let scale = minRadius / dist
                x *= scale
                y *= scale
            }
        }
        return CGSize(width: x, height: y)
    }

    private func customEmojiOffset(for index: Int) -> CGSize {
        let offsets: [CGSize] = [
            CGSize(width: -124, height: -18),
            CGSize(width: 124,  height: -18),
            CGSize(width: 0,    height: -78),
            CGSize(width: 0,    height: 78),
            CGSize(width: -92,  height: 56),
            CGSize(width: 92,   height: 56),
            CGSize(width: -82,  height: -68)
        ]
        return offsets[index % offsets.count]
    }

    private static func loadCustomEmojiOffsets() -> [String: CGSize] {
        guard let raw = UserDefaults.standard.dictionary(forKey: "customEmojiOffsets") as? [String: [Double]] else {
            return [:]
        }
        var result: [String: CGSize] = [:]
        for (k, v) in raw where v.count == 2 {
            result[k] = CGSize(width: v[0], height: v[1])
        }
        return result
    }

    private func saveCustomEmojiOffsets() {
        var raw: [String: [Double]] = [:]
        for (k, v) in customEmojiOffsets {
            raw[k] = [Double(v.width), Double(v.height)]
        }
        UserDefaults.standard.set(raw, forKey: "customEmojiOffsets")
    }

    private func addCustomEmoji(_ emoji: String) {
        let lockedCoreEmojis: Set<String> = ["😊", "😐", "😔", "😡", "😴"]
        if !lockedCoreEmojis.contains(emoji) && !savedCustomEmojis.contains(emoji) {
            let nextIndex = savedCustomEmojis.count
            savedCustomEmojis.append(emoji)
            UserDefaults.standard.set(savedCustomEmojis, forKey: "savedCustomEmojis")
            WatchConnectivityManager.shared.syncContextToWatch()
            if customEmojiOffsets[emoji] == nil {
                customEmojiOffsets[emoji] = customEmojiOffset(for: nextIndex)
                saveCustomEmojiOffsets()
            }
        }
        let profile = spectrum.profile(forCustomEmoji: emoji)
        customEmoji = emoji
        selectedSpectrumMood = nil
        selectedMood = profile.baseMood
        spectrum.selectedMoodId = emoji
    }

    private func removeCustomEmoji(_ emoji: String) {
        savedCustomEmojis.removeAll { $0 == emoji }
        UserDefaults.standard.set(savedCustomEmojis, forKey: "savedCustomEmojis")
        WatchConnectivityManager.shared.syncContextToWatch()
        customEmojiOffsets.removeValue(forKey: emoji)
        saveCustomEmojiOffsets()
        if customEmoji == emoji {
            customEmoji = nil
            selectedSpectrumMood = nil
            selectedMood = nil
            if spectrum.selectedMoodId == emoji {
                spectrum.selectedMoodId = nil
            }
        }
    }

    private func logMood() {
        guard let mood = selectedMood else { return }

        // Automatically stop recording if still recording
        if isRecording {
            stopRecording()
        }

        // Dismiss keyboard
        isNoteFieldFocused = false

        // CAPTURE VALUES IMMEDIATELY to avoid race conditions
        let capturedMood = mood
        let capturedSpectrumMood = selectedSpectrumMood
        let capturedCustomEmoji = customEmoji
        let capturedTags = selectedTags
        let capturedNote = note
        let capturedPhotoData = selectedPhotoData
        let capturedAudioData = recordedAudioData
        let capturedAudioDuration = audioDuration

        let resolvedSpectrumId: String
        let resolvedCustomName: String?
        let resolvedColorHex: String
        let resolvedShapeRaw: String
        if let sm = capturedSpectrumMood {
            resolvedSpectrumId = sm.rawValue
            resolvedCustomName = nil
            resolvedColorHex = MoodThemeManager.hexString(from: spectrum.color(for: sm))
            resolvedShapeRaw = sm.shapeType.rawValue
        } else if let ce = capturedCustomEmoji, !ce.isEmpty {
            let profile = spectrum.profile(forCustomEmoji: ce)
            resolvedSpectrumId = profile.baseSpectrumMood.rawValue
            resolvedCustomName = profile.name.isEmpty ? nil : profile.name
            resolvedColorHex = profile.colorHex
            resolvedShapeRaw = profile.shapeType.rawValue
        } else {
            let cat = SpectrumMoodCategory.fromLegacyV1(capturedMood)
            resolvedSpectrumId = cat.rawValue
            resolvedCustomName = nil
            resolvedColorHex = SpectrumMood(rawValue: cat.rawValue)?.defaultHex ?? "B2A5BD"
            resolvedShapeRaw = SpectrumMood(rawValue: cat.rawValue)?.shapeType.rawValue ?? MoodShapeType.neutralCircle.rawValue
        }

        // Haptic feedback - success vibration
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        // Show button animation
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            justSaved = true
        }

        // Show toast
        showingToast = true

        // START FLYING EMOJI ANIMATION
        flyingEmoji = capturedCustomEmoji ?? capturedMood.emoji
        emojiOpacity = 1.0
        emojiYOffset = 0 // Start at button position
        isAnimatingMood = true

        // Animate emoji dropping down with easeIn (gravity effect)
        withAnimation(.easeIn(duration: 0.7)) {
            emojiYOffset = 400 // Drop distance (adjust based on screen)
        }

        // Fade out emoji as it reaches destination
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(.easeOut(duration: 0.2)) {
                emojiOpacity = 0
            }
        }

        // Add entry to data AFTER animation starts (so it appears when emoji arrives)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            // Add the entry with captured values
            dataManager.addEntry(
                mood: capturedMood,
                customEmoji: capturedCustomEmoji,
                spectrumMood: resolvedSpectrumId,
                customMoodName: resolvedCustomName,
                customColorHex: resolvedColorHex,
                customShape: resolvedShapeRaw,
                note: capturedNote,
                tags: capturedTags,
                photoData: capturedPhotoData,
                audioData: capturedAudioData,
                audioDuration: capturedAudioData != nil ? capturedAudioDuration : nil
            )

            // Get the new entry ID for highlight - with safety check
            DispatchQueue.main.async {
                topTimelineIndex = 0
                if let newEntry = dataManager.getEntriesToday().first {
                    newEntryID = newEntry.id

                    // Clear highlight after brief moment
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        withAnimation(.easeOut(duration: 0.3)) {
                            newEntryID = nil
                        }
                    }
                }
            }

            // Clean up animation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isAnimatingMood = false
                flyingEmoji = ""
                emojiYOffset = 0
            }
        }

        // Reset button text after 1 second, then clear form
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            withAnimation {
                justSaved = false
            }

            // Clear form after button animation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                selectedMood = nil
                selectedSpectrumMood = nil
                customEmoji = nil
                spectrum.selectedMoodId = nil
                selectedTags = []
                note = ""
                selectedPhotoData = nil
                recordedAudioData = nil
                audioDuration = 0

                // Offer Instant Emotional Relief only for heavy/stressed moods (Sad / Angry)
                if capturedMood == .sad || capturedMood == .angry {
                    reliefMood = capturedMood
                    showingReliefSheet = true
                }
            }
        }
    }

    // MARK: - Photo Handling

    // Photo selection is handled by onChange(of: selectedPhotoItem)

    // MARK: - Voice Recording

    private func setupAudioSession() {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])
            try audioSession.setActive(true)
        } catch {
            print("Failed to set up audio session: \(error)")
        }
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        // Request microphone permission
        AVAudioSession.sharedInstance().requestRecordPermission { allowed in
            if allowed {
                DispatchQueue.main.async {
                    self.performStartRecording()
                }
            } else {
                print("Microphone permission denied")
            }
        }
    }

    private func performStartRecording() {
        let audioFilename = getDocumentsDirectory().appendingPathComponent("recording.m4a")

        let settings = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16000,  // Good quality, smaller file size
            AVNumberOfChannelsKey: 1,  // Mono to reduce file size
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
            AVEncoderBitRateKey: 32000  // 32 kbps - good for voice, small files
        ]

        do {
            audioRecorder = try AVAudioRecorder(url: audioFilename, settings: settings)
            audioRecorder?.record()

            isRecording = true
            audioDuration = 0

            // Start timer to update duration
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                self.audioDuration += 0.1
            }
        } catch {
            print("Could not start recording: \(error)")
        }
    }

    private func stopRecording() {
        audioRecorder?.stop()
        isRecording = false
        recordingTimer?.invalidate()
        recordingTimer = nil

        // Load recorded audio data
        let audioFilename = getDocumentsDirectory().appendingPathComponent("recording.m4a")
        recordedAudioData = try? Data(contentsOf: audioFilename)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    }

    private func getDocumentsDirectory() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - Notification-Style Opaque Stack Card
struct NotificationStackCard: View {
    let entry: MoodEntry
    let depth: Int
    let isHighlighted: Bool
    let isDark: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var opaqueBackground: Color {
        if isDark {
            switch depth {
            case 0: return Color(hex: "1B1D33")
            case 1: return Color(hex: "151628")
            default: return Color(hex: "10111F")
            }
        } else {
            switch depth {
            case 0: return Color.white
            case 1: return Color(hex: "F3EEE6")
            default: return Color(hex: "E8E1D6")
            }
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            MoodEmojiView(emoji: entry.displayEmoji, size: 38)

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(entry.resolvedMood.displayName)
                        .font(AppFont.subheadline(design: .rounded))
                        .fontWeight(.bold)
                        .foregroundColor(theme.textPrimary)

                    Spacer()

                    Text("\(entry.date.timeOfDay.emoji) \(entry.formattedTime)")
                        .font(AppFont.caption2(design: .rounded))
                        .foregroundColor(theme.textSecondary)
                }

                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(AppFont.caption(design: .rounded))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                } else if !entry.tags.isEmpty {
                    Text(entry.tags.map { "\($0.icon) \($0.name)" }.joined(separator: " • "))
                        .font(AppFont.caption2(design: .rounded))
                        .foregroundColor(theme.textSecondary)
                        .lineLimit(1)
                }
            }

            if let photoData = entry.resolvedPhotoData {
                AnimatedMediaView(data: photoData, contentMode: .fill)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .opacity(depth == 0 ? 1 : 0)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .background(
            HStack(spacing: 0) {
                Rectangle()
                    .fill(entry.resolvedMood.displayColor)
                    .frame(width: 4)
                opaqueBackground
            }
        )
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    isDark
                        ? LinearGradient(
                            colors: [Color(hex: "00F5D4").opacity(0.45), Color(hex: "9B5DE5").opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        : LinearGradient(colors: [Color(hex: "E5DFD7"), Color(hex: "E5DFD7")], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        )
        .shadow(
            color: isHighlighted ? entry.resolvedMood.displayColor.opacity(0.45) : Color.black.opacity(isDark ? 0.35 : 0.10),
            radius: isHighlighted ? 12 : 8,
            x: 0,
            y: 4
        )
    }
}

// MARK: - Expanded Connected Today's Timeline Sheet (Shot 1 Style)
struct ExpandedTodayTimelineSheet: View {
    let entries: [MoodEntry]
    let isDark: Bool
    let onSelectEntry: (MoodEntry) -> Void

    @Environment(\.dismiss) private var dismiss

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func localizedNote(for note: String) -> String {
        let watchNotes = [
            "Logged from Apple Watch",
            "Von der Apple Watch erfasst",
            "ثبت‌شده از Apple Watch"
        ]
        if watchNotes.contains(note) {
            return L10n.string("Logged from Apple Watch")
        }
        return note
    }

    var body: some View {
        ZStack {
            (isDark ? Color.darkTheme.bgDarker : Color.lightTheme.bgLight)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(L10n.string("Today's Timeline"))
                        .font(AppFont.font(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(theme.textPrimary)

                    Spacer()

                    Text(entries.count == 1 ? L10n.string("\(entries.count) entry today") : L10n.string("\(entries.count) entries today"))
                        .font(AppFont.font(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill((isDark ? Color.white : Color.black).opacity(0.08)))

                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(theme.textSecondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 20)
                        .onEnded { value in
                            if value.translation.height > 60 {
                                dismiss()
                            }
                        }
                )

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            HStack(alignment: .top, spacing: 12) {
                                // Left time + time-of-day icon
                                VStack(spacing: 3) {
                                    Text(entry.formattedTime)
                                        .font(AppFont.caption2(design: .rounded))
                                        .fontWeight(.medium)
                                        .foregroundColor(theme.textSecondary)
                                    Text(entry.date.timeOfDay.emoji)
                                        .font(.system(size: 16))
                                }
                                .frame(width: 54)
                                .padding(.top, 10)

                                // Connected vertical timeline line + colored dot
                                VStack(spacing: 0) {
                                    Circle()
                                        .fill(entry.resolvedMood.displayColor)
                                        .frame(width: 10, height: 10)
                                        .padding(.top, 14)

                                    if index < entries.count - 1 {
                                        Rectangle()
                                            .fill(theme.textSecondary.opacity(0.3))
                                            .frame(width: 2)
                                            .frame(maxHeight: .infinity)
                                    }
                                }
                                .frame(width: 14)

                                // Compact horizontal mood card
                                Button(action: { onSelectEntry(entry) }) {
                                    HStack(spacing: 10) {
                                        MoodEmojiView(emoji: entry.displayEmoji, size: 34)

                                        VStack(alignment: .leading, spacing: 4) {
                                            let resolved = entry.resolvedMood
                                            let displayNote = localizedNote(for: entry.note)
                                            Text(displayNote.isEmpty ? resolved.displayName : "\(resolved.displayName) • \(displayNote)")
                                                .font(AppFont.font(size: 15, weight: .semibold, design: .rounded))
                                                .foregroundColor(theme.textPrimary)
                                                .lineLimit(1)

                                            if !entry.tags.isEmpty {
                                                HStack(spacing: 6) {
                                                    ForEach(entry.tags.prefix(3)) { tag in
                                                        Text("\(tag.icon) \(tag.name)")
                                                            .font(AppFont.font(size: 10, design: .rounded))
                                                            .foregroundColor(theme.textSecondary)
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 2)
                                                            .background(Capsule().fill((isDark ? Color.white : Color.black).opacity(0.08)))
                                                    }
                                                }
                                            }
                                        }

                                        Spacer(minLength: 0)

                                        if let photoData = entry.resolvedPhotoData {
                                            AnimatedMediaView(data: photoData, contentMode: .fill)
                                                .frame(width: 48, height: 48)
                                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                        }
                                    }
                                    .padding(12)
                                    .background(
                                        HStack(spacing: 0) {
                                            Rectangle()
                                                .fill(entry.resolvedMood.displayColor)
                                                .frame(width: 3)
                                            (isDark ? Color.white.opacity(0.08) : Color.white)
                                        }
                                    )
                                    .cornerRadius(14)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14)
                                            .stroke(isDark ? Color.white.opacity(0.1) : Color(hex: "E5DFD7"), lineWidth: 1)
                                    )
                                }
                                .padding(.bottom, 12)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}

// MARK: - Timeline Entry Card

struct TimelineEntryCard: View {
    let entry: MoodEntry
    let isHighlighted: Bool
    let isDark: Bool

    @State private var scale: CGFloat = 1.0

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func localizedNote(for note: String) -> String {
        let watchNotes = [
            "Logged from Apple Watch",
            "Von der Apple Watch erfasst",
            "ثبت‌شده از Apple Watch"
        ]
        if watchNotes.contains(note) {
            return L10n.string("Logged from Apple Watch")
        }
        return note
    }

    var body: some View {
        HStack(alignment: .top, spacing: 15) {
            // Time indicator with emoji
            VStack(spacing: 4) {
                Text(entry.date.timeOfDay.emoji)
                    .font(.system(size: 20))

                Text(entry.formattedTime)
                    .font(AppFont.font(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(theme.textSecondary)
            }
            .frame(width: 50)

            // Mood content card
            VStack(alignment: .leading, spacing: 10) {
                // Mood header
                HStack(spacing: 10) {
                    MoodEmojiView(emoji: entry.displayEmoji, size: 42)

                    Text(entry.resolvedMood.displayName)
                        .font(AppFont.font(size: 17, weight: .semibold, design: .rounded))
                        .foregroundColor(theme.textPrimary)

                    Spacer()
                }

                // Note
                if !entry.note.isEmpty {
                    Text(localizedNote(for: entry.note))
                        .font(AppFont.font(size: 15, design: .rounded))
                        .foregroundColor(theme.textSecondary)
                        .lineSpacing(3)
                        .lineLimit(2)
                }

                // Tags
                if !entry.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(entry.tags) { tag in
                                Text("\(tag.icon) \(tag.name)")
                                    .font(AppFont.font(size: 11, design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        Capsule()
                                            .fill(theme.accent.opacity(0.15))
                                    )
                            }
                        }
                    }
                }

                // Photo / GIF thumbnail (if available)
                if let photoData = entry.resolvedPhotoData {
                    AnimatedMediaView(data: photoData, contentMode: .fill)
                        .frame(height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                // Attachments indicator (voice only, photo is shown above)
                HStack(spacing: 12) {
                    if entry.hasAudio {
                        HStack(spacing: 4) {
                            Image(systemName: "mic.fill")
                                .font(.system(size: 12))
                            Text(L10n.string("Voice"))
                                .font(AppFont.font(size: 11, design: .rounded))
                        }
                        .foregroundColor(theme.accent)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                HStack(spacing: 0) {
                    // Colored left accent
                    Rectangle()
                        .fill(entry.resolvedMood.displayColor)
                        .frame(width: 3)

                    Color.white.opacity(isHighlighted ? 0.15 : 0.08)
                }
            )
            .cornerRadius(20)
            .shadow(
                color: isHighlighted ? entry.resolvedMood.displayColor.opacity(0.4) : Color.black.opacity(0.2),
                radius: isHighlighted ? 12 : 8,
                x: 0,
                y: isHighlighted ? 6 : 4
            )
        }
        .scaleEffect(scale)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: scale)
        .onAppear {
            // Pop-in animation for new entries
            if isHighlighted {
                scale = 0.3
                withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                    scale = 1.0
                }
            }
        }
        .onChange(of: isHighlighted) { highlighted in
            if highlighted {
                // Elastic bounce effect: scale up, overshoot, settle
                scale = 0.3
                withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
                    scale = 1.0
                }
            }
        }
    }
}

// MARK: - Entry Detail Sheet
struct EntryDetailSheet: View {
    let entry: MoodEntry
    let isDark: Bool
    let onDelete: () -> Void

    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) var dismiss
    @State private var showingDeleteAlert = false
    @State private var audioPlayer: AVAudioPlayer?
    @State private var isPlayingAudio = false
    @State private var showingPhoto = false
    @State private var isEditing = false
    @State private var editedCategory: SpectrumMoodCategory = .happy
    @State private var didChangeMood = false
    @State private var editedNote: String = ""
    @State private var editedTags: [MoodTag] = []

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        ZStack {
            // Background
            (isDark ? Color.darkTheme.bgDarker : Color.lightTheme.bgLight)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(formattedDate)
                            .font(AppFont.title2(design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(theme.textPrimary)

                        Text(formattedTime)
                            .font(AppFont.subheadline(design: .rounded))
                            .foregroundColor(theme.textSecondary)
                    }

                    Spacer()

                    Button(action: {
                        if isEditing {
                            if didChangeMood {
                                dataManager.updateEntry(
                                    entry,
                                    mood: editedCategory.v1MoodType,
                                    spectrumMood: editedCategory.rawValue,
                                    clearCustomFields: true,
                                    note: editedNote,
                                    tags: editedTags
                                )
                            } else {
                                dataManager.updateEntry(
                                    entry,
                                    mood: entry.mood,
                                    spectrumMood: entry.spectrumMood,
                                    note: editedNote,
                                    tags: editedTags
                                )
                            }
                            dismiss()
                        } else {
                            editedCategory = entry.resolvedMood.spectrumCategory
                            didChangeMood = false
                            editedNote = entry.note
                            editedTags = entry.tags
                            isEditing = true
                        }
                    }) {
                        Text(isEditing ? "Save" : "Edit")
                            .font(AppFont.subheadline(design: .rounded))
                            .fontWeight(.semibold)
                            .foregroundColor(theme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(theme.accent.opacity(0.15)))
                    }

                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(theme.textSecondary)
                    }
                }
                .padding(.horizontal, 25)
                .padding(.top, 25)
                .padding(.bottom, 20)

                ScrollView {
                    VStack(spacing: 20) {
                        // Mood card
                        if isEditing {
                            VStack(alignment: .leading, spacing: 14) {
                                Text("Mood")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textSecondary)
                                    .textCase(.uppercase)

                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                                    ForEach(SpectrumMoodCategory.allCases) { category in
                                        Button(action: {
                                            editedCategory = category
                                            didChangeMood = true
                                        }) {
                                            VStack(spacing: 4) {
                                                Text(category.emoji).font(.system(size: 28))
                                                Text(category.displayName)
                                                    .font(AppFont.caption2(design: .rounded))
                                                    .foregroundColor(theme.textPrimary)
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .fill(editedCategory == category ? category.mutedAccentColor.opacity(0.3) : Color.clear)
                                            )
                                        }
                                    }
                                }

                                Text("Tags")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textSecondary)
                                    .textCase(.uppercase)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(MoodTag.allCases) { tag in
                                            let selected = editedTags.contains(tag)
                                            Button(action: {
                                                if selected {
                                                    editedTags.removeAll { $0 == tag }
                                                } else {
                                                    editedTags.append(tag)
                                                }
                                            }) {
                                                Text("\(tag.icon) \(tag.name)")
                                                    .font(AppFont.caption(design: .rounded))
                                                    .foregroundColor(selected ? .white : theme.textSecondary)
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 6)
                                                    .background(
                                                        Capsule().fill(selected ? theme.accent : (isDark ? Color.white : Color.black).opacity(0.08))
                                                    )
                                            }
                                        }
                                    }
                                }

                                Text("Note")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textSecondary)
                                    .textCase(.uppercase)

                                TextField("Add a note...", text: $editedNote, axis: .vertical)
                                    .textFieldStyle(.plain)
                                    .foregroundColor(theme.textPrimary)
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill((isDark ? Color.white : Color.black).opacity(0.06))
                                    )
                                    .lineLimit(3...6)
                            }
                            .padding(20)
                            .background(
                                RoundedRectangle(cornerRadius: 20)
                                    .fill((isDark ? Color.white : Color.black).opacity(0.05))
                            )
                        } else {
                            HStack(spacing: 15) {
                                MoodEmojiView(emoji: entry.displayEmoji, size: 64)

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(entry.resolvedMood.displayName)
                                        .font(AppFont.title(design: .rounded))
                                        .fontWeight(.bold)
                                        .foregroundColor(theme.textPrimary)

                                    if !entry.tags.isEmpty {
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 6) {
                                                ForEach(entry.tags) { tag in
                                                    Text("\(tag.icon) \(tag.name)")
                                                        .font(AppFont.caption(design: .rounded))
                                                        .foregroundColor(theme.textSecondary)
                                                        .padding(.horizontal, 8)
                                                        .padding(.vertical, 4)
                                                        .background(
                                                            Capsule()
                                                                .fill(theme.accent.opacity(0.18))
                                                        )
                                                }
                                            }
                                        }
                                    }
                                }

                                Spacer()
                            }
                            .padding(20)
                            .background(
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(entry.resolvedMood.displayColor.opacity(0.15))
                            )

                            // Note
                            if !entry.note.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Note")
                                        .font(AppFont.caption(design: .rounded))
                                        .fontWeight(.semibold)
                                        .foregroundColor(theme.textSecondary)
                                        .textCase(.uppercase)

                                    Text(entry.note)
                                        .font(AppFont.body(design: .rounded))
                                        .foregroundColor(theme.textPrimary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(20)
                                .background(
                                    RoundedRectangle(cornerRadius: 20)
                                        .fill((isDark ? Color.white : Color.black).opacity(0.05))
                                )
                            }
                        }

                        // Photo / GIF
                        if let photoData = entry.resolvedPhotoData {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(photoData.isGIF ? "GIF" : "Photo")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textSecondary)
                                    .textCase(.uppercase)

                                Button(action: { showingPhoto = true }) {
                                    AnimatedMediaView(data: photoData, contentMode: .fill)
                                        .frame(height: 200)
                                        .clipShape(RoundedRectangle(cornerRadius: 16))
                                }
                            }
                        }

                        // Voice recording
                        if entry.hasAudio {
                            Button(action: toggleAudio) {
                                HStack(spacing: 12) {
                                    Image(systemName: isPlayingAudio ? "pause.circle.fill" : "play.circle.fill")
                                        .font(.system(size: 32))
                                        .foregroundColor(theme.accent)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Voice Recording")
                                            .font(AppFont.body(design: .rounded))
                                            .fontWeight(.semibold)
                                            .foregroundColor(theme.textPrimary)

                                        if let duration = entry.audioDuration {
                                            Text(formatDuration(duration))
                                                .font(AppFont.caption(design: .rounded))
                                                .foregroundColor(theme.textSecondary)
                                        }
                                    }

                                    Spacer()
                                }
                                .padding(16)
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(theme.accent.opacity(0.1))
                                )
                            }
                        }

                        // Delete button
                        Button(action: { showingDeleteAlert = true }) {
                            HStack {
                                Image(systemName: "trash")
                                Text("Delete Entry")
                            }
                            .font(.system(.body, design: .rounded))
                            .fontWeight(.semibold)
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(Color.red.opacity(0.1))
                            )
                        }
                    }
                    .padding(.horizontal, 25)
                    .padding(.bottom, 30)
                }
            }
        }
        .sheet(isPresented: $showingPhoto) {
            if let photoData = entry.resolvedPhotoData {
                ZStack {
                    Color.black.ignoresSafeArea()

                    VStack {
                        HStack {
                            Spacer()
                            Button(action: { showingPhoto = false }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title)
                                    .foregroundColor(.white)
                            }
                            .padding()
                        }

                        AnimatedMediaView(data: photoData, contentMode: .fit)

                        Spacer()
                    }
                }
            }
        }
        .alert("Delete Entry", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                onDelete()
            }
        } message: {
            Text("Are you sure you want to delete this mood entry?")
        }
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.currentLocale
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        return formatter.string(from: entry.date)
    }

    private var formattedTime: String {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.currentLocale
        formatter.timeStyle = .short
        return formatter.string(from: entry.date)
    }

    private func toggleAudio() {
        guard let audioData = entry.resolvedAudioData else { return }

        if isPlayingAudio {
            audioPlayer?.stop()
            audioPlayer = nil
            isPlayingAudio = false
        } else {
            do {
                audioPlayer = try AVAudioPlayer(data: audioData)
                audioPlayer?.play()
                isPlayingAudio = true

                DispatchQueue.main.asyncAfter(deadline: .now() + (entry.audioDuration ?? 0)) {
                    isPlayingAudio = false
                }
            } catch {
                print("Error playing audio: \(error)")
            }
        }
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - Floating Mood Button (Onboarding style + optional Drag)
private struct EditableEmojiID: Identifiable {
    let id: String
}

struct FloatingMoodButton: View {
    let emoji: String
    var symbolName: String? = nil
    let label: String?
    let accentColor: Color
    let isSelected: Bool
    let baseOffset: CGSize
    let delay: Double
    @Binding var isAnimating: Bool
    let isDark: Bool
    var onDragEnd: ((CGSize) -> Void)? = nil
    let action: () -> Void

    @State private var floatY: CGFloat = 0
    @State private var pulseScale: CGFloat = 1.0
    @State private var dragDelta: CGSize = .zero
    @State private var isDragging: Bool = false

    var body: some View {
        let baseView = VStack(spacing: 2) {
            Text(emoji)
                .font(.system(size: isSelected ? 34 : 28))
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(isSelected ? accentColor.opacity(isDark ? 0.25 : 0.22) : Color.clear)
                        .overlay(
                            Circle()
                                .stroke(isSelected ? accentColor.opacity(0.75) : Color.clear, lineWidth: 1.5)
                        )
                )
        }
        .padding(6)
        .contentShape(Rectangle())
        .scaleEffect(isDragging ? 1.22 : (isSelected ? 1.15 : pulseScale))
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: isSelected)
        .animation(.spring(response: 0.2, dampingFraction: 0.7), value: isDragging)
        .offset(
            x: baseOffset.width + dragDelta.width,
            y: baseOffset.height + dragDelta.height + (isDragging ? 0 : floatY)
        )
        .onAppear {
            withAnimation(
                .easeInOut(duration: 2.2)
                .repeatForever(autoreverses: true)
                .delay(delay)
            ) {
                floatY = isAnimating ? -7 : 7
            }
            withAnimation(
                .easeInOut(duration: 1.8 + (delay * 0.45))
                .repeatForever(autoreverses: true)
                .delay(delay * 0.7)
            ) {
                pulseScale = isAnimating ? 1.12 : 0.94
            }
        }
        .onTapGesture {
            action()
        }

        if let onDragEnd {
            baseView.highPriorityGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        if !isDragging {
                            isDragging = true
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        dragDelta = value.translation
                    }
                    .onEnded { value in
                        isDragging = false
                        let rawX = baseOffset.width + value.translation.width
                        let rawY = baseOffset.height + value.translation.height
                        let clamped = CGSize(
                            width: min(max(rawX, -135), 135),
                            height: min(max(rawY, -62), 62)
                        )
                        dragDelta = .zero
                        onDragEnd(clamped)
                    }
            )
        } else {
            baseView
        }
    }
}

// MARK: - Custom Emoji Picker Sheet (Telegram-style Categories)
struct CustomEmojiPickerSheet: View {
    let isDark: Bool
    let savedEmojis: [String]
    let onSelect: (String) -> Void
    let onDelete: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var typedEmoji: String = ""
    @State private var selectedCategory: EmojiCategory = .smileys

    enum EmojiCategory: String, CaseIterable {
        case smileys = "😀 Smileys"
        case people = "🙋 People"
        case hearts = "❤️ Love"
        case gestures = "🙌 Hands"
        case activities = "⚽️ Activity"
        case nature = "🌿 Nature"
        case food = "☕️ Food"
        case symbols = "✨ Vibes"

        var emojis: [String] {
            switch self {
            case .people:
                return [
                    "👶","👧","🧒","👦","👩","🧑","👨","👵","🧓","👴",
                    "🤰","🫃","🫄","🤱","👩‍🍼","🧑‍🍼","👨‍🍼",
                    "🙋‍♀️","🙋","🙋‍♂️","💁‍♀️","💁","💁‍♂️","🙆‍♀️","🙆","🙆‍♂️",
                    "🙅‍♀️","🙅","🙅‍♂️","🤷‍♀️","🤷","🤷‍♂️","🤦‍♀️","🤦","🤦‍♂️",
                    "🙇‍♀️","🙇","🙇‍♂️","🧏‍♀️","🧏","🧏‍♂️","💆‍♀️","💆","💆‍♂️",
                    "💇‍♀️","💇","💇‍♂️","🧑‍💻","👩‍⚕️","👨‍⚕️","🧑‍🎓","👩‍🍳","🧑‍🎨",
                    "🧑‍🚀","👰","🤵","🧚","🧜‍♀️","🧝","🫂","👫","👭","👬","👪"
                ]
            case .smileys:
                return [
                    "😀","😃","😄","😁","😆","😅","🤣","😂","🙂","🙃","😉","😊",
                    "😇","🥰","😍","🤩","😘","😗","😚","😙","🥲","😋","😛","😜",
                    "🤪","😝","🤑","🤗","🤭","🤫","🤔","🤐","🤨","😐","😑","😶",
                    "😏","😒","🙄","😬","😮‍💨","🤥","😌","😔","😪","🤤","😴","😷",
                    "🤒","🤕","🤢","🤮","🤧","🥵","🥶","🥴","😵","😵‍💫","🤯","🤠",
                    "🥳","🥸","😎","🤓","🧐","😕","😟","🙁","😮","😯","😲","😳",
                    "🥺","😦","😧","😨","😰","😥","😢","😭","😱","😖","😣","😞",
                    "😓","😩","😫","🥱","😤","😡","😠","🤬","😈","👿","💀","🤡"
                ]
            case .hearts:
                return [
                    "❤️","🧡","💛","💚","💙","💜","🖤","🤍","🤎","💔","❤️‍🔥","❤️‍🩹",
                    "💕","💞","💓","💗","💖","💘","💝","💟","🫶","🫂","💋","💌"
                ]
            case .gestures:
                return [
                    "👍","👎","👌","🤌","🤏","✌️","🤞","🤟","🤘","🤙","👈","👉",
                    "👆","👇","☝️","👋","🤚","🖐️","✋","🖖","👏","🙌","🤲","🙏",
                    "🤝","💪","🦾","✍️","🤳","💃","🕺","🧘","🏃","🚶"
                ]
            case .activities:
                return [
                    "⚽️","🏀","🏈","⚾️","🎾","🏐","🎱","🏓","🏸","🥊","🥋","⛳️",
                    "🏋️","🚴","🏊","🧗","⛷️","🏂","🎮","🎲","🎯","🎨","🎬","🎤",
                    "🎧","🎼","🎹","🎸","📚","✈️","🚗","🏖️","🏕️","🎉","🎊","🎁"
                ]
            case .nature:
                return [
                    "☀️","🌤️","⛅️","🌥️","🌦️","🌧️","⛈️","🌩️","❄️","🌬️","🌈","⭐",
                    "🌟","✨","⚡","🔥","💧","🌊","🌸","🌺","🌻","🌹","🌷","🌱",
                    "🌿","🍀","🍁","🍂","🌳","🌴","🦋","🐝","🐶","🐱","🦊","🐻"
                ]
            case .food:
                return [
                    "☕️","🍵","🧋","🥤","🍷","🍸","🍹","🍺","🥂","🍾","🥐","🥯",
                    "🥞","🧇","🍳","🍕","🍔","🍟","🌮","🍣","🍜","🍝","🥗","🍎",
                    "🍓","🍒","🍑","🍉","🥑","🍫","🍪","🍰","🧁","🍦","🍩","🍿"
                ]
            case .symbols:
                return [
                    "💯","💢","💥","💫","💦","💨","🕳️","💤","🎵","🎶","💭","💬",
                    "🔔","🔕","📢","💡","🔋","🪫","🔑","🔒","💎","👑","🏆","🥇",
                    "🚀","🛸","🔮","🧿","🪬","☮️","☯️","♾️","✅","❌","❗️","❓"
                ]
            }
        }
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        ZStack {
            (isDark ? Color.darkTheme.bgDarker : Color.lightTheme.bgLight)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Add Custom Emoji")
                        .font(AppFont.title3(design: .rounded))
                        .fontWeight(.bold)
                        .foregroundColor(theme.textPrimary)
                    Spacer()
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(theme.textSecondary)
                    }
                }

                // Saved custom emojis with 1-tap delete
                if !savedEmojis.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your Saved Emojis (tap × to remove)")
                            .font(AppFont.caption2(design: .rounded))
                            .fontWeight(.medium)
                            .foregroundColor(theme.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(savedEmojis, id: \.self) { emoji in
                                    ZStack(alignment: .topTrailing) {
                                        Button(action: { onSelect(emoji) }) {
                                            Text(emoji)
                                                .font(.system(size: 28))
                                                .frame(width: 44, height: 44)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 12)
                                                        .fill(theme.accent.opacity(0.18))
                                                )
                                        }

                                        Button(action: {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            onDelete(emoji)
                                        }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 15))
                                                .foregroundColor(.red)
                                                .background(Circle().fill(Color.white))
                                        }
                                        .offset(x: 5, y: -5)
                                    }
                                    .padding(.top, 5)
                                }
                            }
                        }
                    }
                }

                // Type any emoji from keyboard
                HStack(spacing: 10) {
                    TextField("Type or paste any emoji...", text: $typedEmoji)
                        .textFieldStyle(.plain)
                        .foregroundColor(theme.textPrimary)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill((isDark ? Color.white : Color.black).opacity(0.08))
                        )

                    Button("Add") {
                        let trimmed = typedEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let firstChar = trimmed.first {
                            onSelect(String(firstChar))
                        }
                    }
                    .font(AppFont.subheadline(design: .rounded))
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(theme.accent))
                    .disabled(typedEmoji.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                // Category Tabs (Telegram-style)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EmojiCategory.allCases, id: \.self) { category in
                            let selected = selectedCategory == category
                            Button(action: {
                                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                selectedCategory = category
                            }) {
                                Text(category.rawValue)
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(selected ? .semibold : .regular)
                                    .foregroundColor(selected ? .white : theme.textSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule()
                                            .fill(selected ? theme.accent : (isDark ? Color.white : Color.black).opacity(0.08))
                                    )
                            }
                        }
                    }
                }

                // Scrollable Emoji Grid
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                        ForEach(selectedCategory.emojis, id: \.self) { emoji in
                            Button(action: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSelect(emoji)
                            }) {
                                Text(emoji)
                                    .font(.system(size: 30))
                                    .frame(width: 46, height: 46)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill((isDark ? Color.white : Color.black).opacity(0.06))
                                    )
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
            }
            .padding(20)
        }
    }
}

// MARK: - Mood Plant Garden Sheet (with 21-Day Time Capsule, Gold Theme & Debug Tools)
struct MoodPlantGardenSheet: View {
    let currentStreak: Int
    let isDark: Bool
    @Binding var debugStreakOverride: Int?

    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("timeCapsuleNote") private var timeCapsuleNote: String = ""
    @AppStorage("goldRewardThemeEnabled") private var goldRewardThemeEnabled: Bool = false
    @State private var capsuleDraft: String = ""
    @State private var seededNotice = false
    @State private var selectedMilestone: PersonalMilestone? = nil

    private let stages: [(emoji: String, title: String, daysLabel: String, minDays: Int)] = [
        ("🌱", "Seedling", "0-1d", 1),
        ("🌿", "Sprout", "2-4d", 2),
        ("🪴", "Growing", "5-9d", 5),
        ("🌷", "Blooming", "10-20d", 10),
        ("🌳", "Radiant", "21+d", 21)
    ]

    private var activeStageIndex: Int {
        switch currentStreak {
        case 0...1: return 0
        case 2...4: return 1
        case 5...9: return 2
        case 10...20: return 3
        default: return 4
        }
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        ZStack {
            DarkThemeBackground(isDark: isDark)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    HStack {
                        Text("Your Mood Garden")
                            .font(AppFont.title3(design: .serif))
                            .fontWeight(.semibold)
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        Button(action: { dismiss() }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(theme.textSecondary)
                        }
                    }

                    // Active stage showcase (primary visual element)
                    VStack(spacing: 6) {
                        Text(stages[activeStageIndex].emoji)
                            .font(.system(size: 68))
                            .shadow(color: currentStreak >= 21 ? Color(hex: "F2A65A").opacity(0.55) : .clear, radius: 14)
                        Text(stages[activeStageIndex].title)
                            .font(AppFont.headline(design: .serif))
                            .foregroundColor(theme.textPrimary)
                        Text("\(currentStreak)-day streak")
                            .font(AppFont.caption(design: .rounded))
                            .foregroundColor(currentStreak >= 21 ? Color(hex: "F2A65A") : theme.accent)
                    }

                    // Compact Personal Statistics Bar (Lifetime + Consistency)
                    HStack(spacing: 0) {
                        gardenStatColumn(value: "\(dataManager.totalLifetimeCheckIns)", label: "Check-ins")
                        Divider().frame(height: 24).opacity(0.35)
                        gardenStatColumn(value: "\(currentStreak)d", label: "Current")
                        Divider().frame(height: 24).opacity(0.35)
                        gardenStatColumn(value: "\(max(dataManager.longestStreak, currentStreak))d", label: "Longest")
                        Divider().frame(height: 24).opacity(0.35)
                        gardenStatColumn(value: "\(dataManager.totalDaysLogged)", label: "Days")
                    }
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill((isDark ? Color.white : Color.black).opacity(0.05))
                    )

                // 21-Day Habit Master Reward: Time Capsule + Gold Aura Theme
                if currentStreak >= 21 {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Text("🏆")
                                .font(.system(size: 24))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("21-Day Habit Master Unlocked!")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.bold)
                                    .foregroundColor(theme.textPrimary)
                                Text("Time Capsule + Gold Aura Theme")
                                    .font(AppFont.caption2(design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                            }
                            Spacer()
                            ShareLink(
                                item: "🌳✨ I just completed a 21-day mindfulness & mood tracking streak on MoodFlex!"
                            ) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)
                                    .padding(8)
                                    .background(Circle().fill(Color(hex: "F2A65A")))
                            }
                        }

                        Toggle("✨ 21-Day Gold Save Button", isOn: $goldRewardThemeEnabled)
                            .font(AppFont.caption(design: .rounded))
                            .foregroundColor(theme.textPrimary)
                            .tint(Color(hex: "F2A65A"))

                        if !timeCapsuleNote.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("💌 Your Day-1 Time Capsule:")
                                    .font(AppFont.caption2(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(Color(hex: "F2A65A"))
                                Text("“\(timeCapsuleNote)”")
                                    .font(AppFont.caption(design: .rounded))
                                    .foregroundColor(theme.textPrimary)
                                Text(factual21DayStats)
                                    .font(AppFont.caption2(design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill((isDark ? Color.black : Color.white).opacity(0.25)))
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color(hex: "F2A65A").opacity(0.16))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color(hex: "F2A65A").opacity(0.5), lineWidth: 1)
                    )
                } else {
                    // Seal a Time Capsule for Day 21
                    VStack(alignment: .leading, spacing: 6) {
                        Text(timeCapsuleNote.isEmpty ? "💌 21-Day Time Capsule (Unlocks at Day 21)" : "🔒 Time Capsule Sealed for Day 21")
                            .font(AppFont.caption(design: .rounded))
                            .fontWeight(.semibold)
                            .foregroundColor(theme.textPrimary)

                        if timeCapsuleNote.isEmpty {
                            HStack(spacing: 8) {
                                TextField("Note to your future self...", text: $capsuleDraft)
                                    .textFieldStyle(.plain)
                                    .font(AppFont.caption(design: .rounded))
                                    .foregroundColor(theme.textPrimary)
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 10).fill((isDark ? Color.white : Color.black).opacity(0.08)))

                                Button("Seal") {
                                    let trimmed = capsuleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    timeCapsuleNote = trimmed
                                    capsuleDraft = ""
                                }
                                .font(AppFont.caption(design: .rounded))
                                .fontWeight(.bold)
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(theme.accent))
                            }
                        } else {
                            Text("Your note is safely locked until you reach a 21-day streak.")
                                .font(AppFont.caption2(design: .rounded))
                                .foregroundColor(theme.textSecondary)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill((isDark ? Color.white : Color.black).opacity(0.05)))
                }

                // All 5 stages
                HStack(spacing: 8) {
                    ForEach(Array(stages.enumerated()), id: \.offset) { index, stage in
                        let isUnlocked = index <= activeStageIndex
                        VStack(spacing: 4) {
                            Text(stage.emoji)
                                .font(.system(size: 26))
                                .opacity(isUnlocked ? 1.0 : 0.3)
                            Text(stage.title)
                                .font(AppFont.font(size: 10, design: .rounded))
                                .fontWeight(index == activeStageIndex ? .bold : .regular)
                                .foregroundColor(isUnlocked ? theme.textPrimary : theme.textSecondary.opacity(0.5))
                            Text(stage.daysLabel)
                                .font(AppFont.font(size: 9, design: .rounded))
                                .foregroundColor(theme.textSecondary.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(index == activeStageIndex ? theme.accent.opacity(0.2) : (isDark ? Color.white : Color.black).opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(index == activeStageIndex ? theme.accent : Color.clear, lineWidth: 1.5)
                        )
                    }
                }

                // Milestones & Achievements (below plant progress)
                let milestones = dataManager.personalMilestones(effectiveStreak: currentStreak)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Milestones & Achievements")
                            .font(AppFont.subheadline(design: .serif))
                            .fontWeight(.semibold)
                            .foregroundColor(theme.textPrimary)
                        Spacer()
                        let unlockedCount = milestones.filter(\.unlocked).count
                        Text("\(unlockedCount)/\(milestones.count)")
                            .font(AppFont.caption(design: .rounded))
                            .foregroundColor(theme.textSecondary)
                    }

                    VStack(spacing: 8) {
                        ForEach(milestones) { item in
                            Button(action: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedMilestone = (selectedMilestone?.id == item.id) ? nil : item
                                }
                            }) {
                                HStack(spacing: 12) {
                                    Text(item.emoji)
                                        .font(.system(size: 24))
                                        .opacity(item.unlocked ? 1.0 : 0.32)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(AppFont.subheadline(design: .rounded))
                                            .fontWeight(item.unlocked ? .semibold : .regular)
                                            .foregroundColor(item.unlocked ? theme.textPrimary : theme.textSecondary.opacity(0.65))
                                        Text(item.detail)
                                            .font(AppFont.caption2(design: .rounded))
                                            .foregroundColor(theme.textSecondary.opacity(item.unlocked ? 0.9 : 0.6))
                                            .lineLimit(selectedMilestone?.id == item.id ? 3 : 1)
                                    }

                                    Spacer()

                                    Image(systemName: item.unlocked ? "checkmark.circle.fill" : "lock.fill")
                                        .font(.system(size: 14))
                                        .foregroundColor(item.unlocked ? theme.accent : theme.textSecondary.opacity(0.4))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(item.unlocked ? theme.accent.opacity(0.10) : (isDark ? Color.white : Color.black).opacity(0.03))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 4)

                #if DEBUG
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Debug Stage Preview")
                            .font(AppFont.caption2(design: .rounded))
                            .fontWeight(.semibold)
                            .foregroundColor(theme.textSecondary)
                        Spacer()
                        if debugStreakOverride != nil {
                            Button("Reset") {
                                debugStreakOverride = nil
                            }
                            .font(AppFont.caption2(design: .rounded))
                            .foregroundColor(theme.accent)
                        }
                    }

                    HStack(spacing: 8) {
                        ForEach(stages, id: \.title) { stage in
                            Button(action: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                debugStreakOverride = stage.minDays
                            }) {
                                Text("\(stage.emoji) \(stage.minDays)d")
                                    .font(AppFont.font(size: 11, design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(debugStreakOverride == stage.minDays ? .white : theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule()
                                            .fill(debugStreakOverride == stage.minDays ? theme.accent : (isDark ? Color.white : Color.black).opacity(0.08))
                                    )
                            }
                        }
                    }

                    Button(action: {
                        dataManager.seedMultiMonthSampleData()
                        seededNotice = true
                    }) {
                        Text(seededNotice ? "✓ Seeded 6 Months of Sample Entries!" : "📅 Seed 6 Months Sample Data (for Calendar/Memories)")
                            .font(AppFont.font(size: 11, design: .rounded))
                            .fontWeight(.semibold)
                            .foregroundColor(theme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(theme.accent.opacity(0.14)))
                    }
                }
                .padding(.top, 4)
                #endif

                Spacer(minLength: 10)
            }
            .padding(22)
            }
        }
    }

    private func gardenStatColumn(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(AppFont.headline(design: .rounded))
                .fontWeight(.bold)
                .foregroundColor(theme.textPrimary)
            Text(label)
                .font(AppFont.font(size: 10, design: .rounded))
                .foregroundColor(theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var factual21DayStats: String {
        let cutoff = Calendar.current.date(byAdding: .day, value: -21, to: Date()) ?? Date()
        let recent = dataManager.entries.filter { $0.date >= cutoff }
        guard !recent.isEmpty else { return "No entries recorded in the last 21 days yet." }
        let happyCount = recent.filter { $0.mood == .happy }.count
        let pct = Int((Double(happyCount) / Double(recent.count)) * 100)
        return "Real stats (21d): \(recent.count) check-ins • \(pct)% Happy"
    }
}

private struct SheetCornerRadiusModifier: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.presentationCornerRadius(radius)
        } else {
            content
        }
    }
}

// MARK: - Instant Emotional Relief Sheet (Box Breathing + Gratitude)
struct InstantReliefSheet: View {
    let mood: MoodType
    let isDark: Bool
    let onSaveGratitude: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isBreathing = false
    @State private var phaseIndex = 0
    @State private var secondsLeft = 4
    @State private var completedCycles = 0
    @State private var circleScale: CGFloat = 0.72
    @State private var phaseProgress: CGFloat = 0
    @State private var idleWobble = false
    @State private var breathingTimer: Timer?
    @State private var gratitudeText = ""
    @State private var savedGratitude = false
    @AppStorage("humanBreathSoundStyle") private var breathSoundStyleRaw: String = HumanBreathSoundStyle.nasal.rawValue
    @StateObject private var oceanAudio = OceanBreathAudioEngine()

    private var selectedBreathStyle: HumanBreathSoundStyle {
        HumanBreathSoundStyle(rawValue: breathSoundStyleRaw) ?? .nasal
    }

    private let phases = ["Breathe in", "Hold", "Breathe out", "Hold"]

    private var companionEmoji: String {
        if !isBreathing && completedCycles >= 3 {
            return "😊"
        }
        if !isBreathing && completedCycles == 0 {
            return "🥹"
        }
        if isBreathing && phaseIndex == 0 {
            return "🌬️"
        }
        if isBreathing && phaseIndex == 2 {
            return "😮‍💨"
        }
        if completedCycles >= 2 { return "😊" }
        if completedCycles >= 1 { return "😌" }
        switch phaseIndex {
        case 0, 1: return "😌"
        default: return "😊"
        }
    }

    private var companionMessage: String {
        if !isBreathing && completedCycles >= 3 {
            return "Well done"
        }
        if !isBreathing && completedCycles == 0 {
            return "Let's breathe together"
        }
        return phases[phaseIndex]
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    // Matte Scandinavian Sage Palette
    private var reliefBgColor: Color { isDark ? Color(hex: "18201C") : Color(hex: "F3F6F2") }
    private var reliefCircleColor: Color { isDark ? Color(hex: "28362F") : Color(hex: "D1E2D6") }
    private var reliefRingColor: Color { Color(hex: "83A995") }
    private var reliefTextColor: Color { isDark ? Color(hex: "E6EFE9") : Color(hex: "354C40") }
    private var reliefSecondaryText: Color { isDark ? Color(hex: "9EB8AC") : Color(hex: "5E7669") }
    private var reliefInactiveDot: Color { isDark ? Color(hex: "36443D") : Color(hex: "D3DDD6") }

    var body: some View {
        VStack(spacing: 10) {
            if !isBreathing {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Take a Gentle Moment")
                            .font(AppFont.headline(design: .serif))
                            .fontWeight(.medium)
                            .foregroundColor(reliefTextColor)
                        Text("Reset after feeling \(mood.name.lowercased())")
                            .font(AppFont.caption())
                            .foregroundColor(reliefSecondaryText)
                    }
                    Spacer(minLength: 8)
                    Button(action: { stopBreathing(); dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(reliefSecondaryText)
                    }
                }
                .padding(.top, 26)
            } else {
                Spacer(minLength: 14)
            }

            // 1. Large Animated Circle + Clay Emoji
            ZStack {
                Circle()
                    .fill(reliefCircleColor)
                    .frame(width: 170, height: 170)
                    .scaleEffect(circleScale)

                Circle()
                    .stroke(reliefRingColor.opacity(0.28), lineWidth: 2)
                    .frame(width: 170, height: 170)
                    .scaleEffect(circleScale)

                if isBreathing {
                    Circle()
                        .trim(from: 0, to: phaseProgress)
                        .stroke(reliefRingColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .frame(width: 170, height: 170)
                        .rotationEffect(.degrees(-90))
                        .scaleEffect(circleScale)
                }

                let isBreathPhaseEmoji = isBreathing && (phaseIndex == 0 || phaseIndex == 2)
                MoodEmojiView(emoji: companionEmoji, size: isBreathPhaseEmoji ? 116 : 92)
                    .scaleEffect(isBreathing ? circleScale : 1.0)
                    .rotationEffect(.degrees(!isBreathing && idleWobble ? -3 : (!isBreathing ? 3 : 0)))
                    .animation(.easeInOut(duration: 0.45), value: companionEmoji)
            }
            .frame(height: isBreathing ? 186 : 152)
            .onTapGesture {
                isBreathing ? stopBreathing() : startBreathing()
            }

            // 2. Single Clean Phrase right below the emoji (no background, no pill, no countdown)
            Text(companionMessage)
                .font(AppFont.font(size: 22, weight: .regular, design: .serif))
                .foregroundColor(reliefTextColor)
                .animation(.easeInOut(duration: 0.3), value: companionMessage)

            if isBreathing {
                // 3. Three Small Progress Dots (7pt)
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { idx in
                        Circle()
                            .fill(idx <= completedCycles ? reliefRingColor : reliefInactiveDot)
                            .frame(width: 7, height: 7)
                            .animation(.easeInOut(duration: 0.3), value: completedCycles)
                    }
                }
                .padding(.top, 2)

                // 4. Minimal Pause / Play Icon Button
                Button(action: { stopBreathing() }) {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(reliefTextColor.opacity(0.75))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .accessibilityLabel("Pause breathing")

                breathSoundPicker

                Spacer(minLength: 8)
            } else {
                Button(action: { startBreathing() }) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13))
                        Text(completedCycles >= 3 ? "Breathe Again" : "Breathe Together")
                            .font(.system(.subheadline, design: .default))
                            .fontWeight(.semibold)
                    }
                    .foregroundColor(reliefBgColor)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(reliefRingColor))
                }
                .padding(.top, 2)

                breathSoundPicker

                Spacer(minLength: 0)

                Divider()
                    .background(reliefSecondaryText.opacity(0.22))
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Or note one small good thing today:")
                        .font(AppFont.caption())
                        .foregroundColor(reliefSecondaryText)

                    HStack(spacing: 8) {
                        TextField(
                            "",
                            text: $gratitudeText,
                            prompt: Text("I'm grateful for...").foregroundColor(reliefSecondaryText.opacity(0.75))
                        )
                        .textFieldStyle(.plain)
                        .foregroundColor(reliefTextColor)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(reliefCircleColor.opacity(0.65))
                        )

                        Button(savedGratitude ? "Saved ✓" : "Save") {
                            let trimmed = gratitudeText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            onSaveGratitude(trimmed)
                            savedGratitude = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                stopBreathing()
                                dismiss()
                            }
                        }
                        .font(AppFont.caption())
                        .fontWeight(.semibold)
                        .foregroundColor(reliefBgColor)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(reliefRingColor))
                        .disabled(gratitudeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(reliefBgColor.ignoresSafeArea())
        .onAppear {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                idleWobble = true
            }
        }
        .onDisappear {
            stopBreathing()
        }
    }

    private var breathSoundPicker: some View {
        HStack(spacing: 6) {
            ForEach(HumanBreathSoundStyle.allCases) { style in
                let isSelected = selectedBreathStyle == style
                Button {
                    breathSoundStyleRaw = style.rawValue
                    oceanAudio.setStyle(style)
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text(style.title)
                        .font(AppFont.font(size: 12, weight: isSelected ? .semibold : .medium, design: .rounded))
                        .foregroundColor(isSelected ? reliefBgColor : reliefSecondaryText)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? reliefRingColor : reliefCircleColor.opacity(0.65))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 2)
    }

    private func duration(for index: Int) -> Int {
        (index == 1 || index == 3) ? 2 : 4
    }

    private func startBreathing() {
        stopBreathing()
        if completedCycles >= 3 { completedCycles = 0 }
        isBreathing = true
        phaseIndex = 0
        secondsLeft = duration(for: 0)
        oceanAudio.setStyle(selectedBreathStyle)
        oceanAudio.start()
        animatePhase()

        breathingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            if secondsLeft > 1 {
                secondsLeft -= 1
            } else {
                let next = (phaseIndex + 1) % phases.count
                if next == 0 {
                    completedCycles += 1
                    if completedCycles >= 3 {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        stopBreathing()
                        return
                    }
                }
                phaseIndex = next
                secondsLeft = duration(for: next)
                animatePhase()
            }
        }
    }

    private func animatePhase() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        oceanAudio.setPhase(phaseIndex)
        let dur = Double(duration(for: phaseIndex))
        phaseProgress = 0
        withAnimation(.linear(duration: dur)) {
            phaseProgress = 1.0
        }
        withAnimation(.easeInOut(duration: max(0.3, dur - 0.1))) {
            switch phaseIndex {
            case 0, 1: circleScale = 1.12
            default: circleScale = 0.72
            }
        }
    }

    private func stopBreathing() {
        isBreathing = false
        oceanAudio.stop()
        breathingTimer?.invalidate()
        breathingTimer = nil
        phaseProgress = 0
        secondsLeft = duration(for: 0)
        withAnimation(.easeOut(duration: 0.3)) {
            circleScale = 0.72
        }
    }
}

// MARK: - Interactive Weekly Mood Story (Centered Floating Card over Dimmed Page)
#Preview {
    HomeView()
        .environmentObject(DataManager())
}


// MARK: - Add Details Bottom Sheet (Activities, Note, Photo, Voice)
struct AddDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isDark: Bool
    @Binding var selectedTags: [MoodTag]
    @Binding var note: String
    @Binding var selectedPhotoData: Data?
    @Binding var recordedAudioData: Data?
    @Binding var audioDuration: TimeInterval
    @Binding var isRecording: Bool
    let onToggleRecording: () -> Void
    let onShowPhotoOptions: () -> Void
    let formatDuration: (TimeInterval) -> String

    @State private var showingPhotoOptions = false
    @State private var showingCamera = false
    @State private var showingGallery = false

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var hasAnyDetails: Bool {
        !selectedTags.isEmpty ||
        !note.isEmpty ||
        selectedPhotoData != nil ||
        recordedAudioData != nil
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                (isDark ? Color(hex: "191E1C") : Color(hex: "F7F5F0"))
                    .ignoresSafeArea()
                    .onTapGesture { dismissKeyboard() }

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Activities / Influence Tags
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(L10n.string("What's influencing your mood?"))
                                    .font(AppFont.font(size: 15, weight: .medium, design: .serif))
                                    .foregroundColor(theme.textPrimary)

                                Spacer()

                                if !selectedTags.isEmpty {
                                    Button(action: {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        selectedTags.removeAll()
                                    }) {
                                        Text(L10n.string("Clear"))
                                            .font(AppFont.font(size: 13, weight: .medium))
                                            .foregroundColor(theme.accent)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 8)], spacing: 8) {
                                ForEach(MoodTag.allCases) { tag in
                                    let isSelected = selectedTags.contains(tag)
                                    Button(action: {
                                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                                        if isSelected {
                                            selectedTags.removeAll { $0 == tag }
                                        } else {
                                            selectedTags.append(tag)
                                        }
                                    }) {
                                        HStack(spacing: 5) {
                                            Text(tag.icon)
                                                .font(.system(size: 14))
                                            Text(tag.name)
                                                .font(AppFont.font(size: 12, weight: isSelected ? .semibold : .regular))
                                                .lineLimit(1)
                                        }
                                        .foregroundColor(isSelected ? tag.pillColor.accessibleForeground : theme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .padding(.horizontal, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12)
                                                .fill(isSelected ? tag.pillColor : tag.pillColor.opacity(isDark ? 0.14 : 0.16))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(isSelected ? tag.pillColor : tag.pillColor.opacity(0.28), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Note & Separate Photo / Voice Actions
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L10n.string("Note & Attachments"))
                                .font(AppFont.font(size: 15, weight: .medium, design: .serif))
                                .foregroundColor(theme.textPrimary)

                            TextField(
                                "",
                                text: $note,
                                prompt: Text(L10n.string("Write a few thoughts...")).foregroundColor(theme.textSecondary.opacity(0.75)),
                                axis: .vertical
                            )
                            .font(AppFont.font(size: 15))
                            .lineLimit(2...6)
                            .foregroundColor(theme.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7"), lineWidth: 1)
                                    )
                            )

                            HStack(spacing: 12) {
                                Button(action: {
                                    dismissKeyboard()
                                    showingPhotoOptions = true
                                }) {
                                    HStack(spacing: 8) {
                                        Image(systemName: selectedPhotoData != nil ? "camera.fill" : "camera")
                                            .font(.system(size: 16))
                                            .foregroundColor(selectedPhotoData != nil ? theme.accent : theme.textSecondary)
                                        Text(L10n.string("Add Photo"))
                                            .font(AppFont.font(size: 14, weight: .medium))
                                            .foregroundColor(selectedPhotoData != nil ? theme.accent : theme.textPrimary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .stroke(selectedPhotoData != nil ? theme.accent.opacity(0.6) : (isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7")), lineWidth: 1)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)

                                Button(action: {
                                    dismissKeyboard()
                                    onToggleRecording()
                                }) {
                                    HStack(spacing: 8) {
                                        Image(systemName: isRecording ? "stop.circle.fill" : (recordedAudioData != nil ? "waveform" : "mic"))
                                            .font(.system(size: 16))
                                            .foregroundColor(isRecording ? .red : (recordedAudioData != nil ? theme.accent : theme.textSecondary))
                                        Text(isRecording ? formatDuration(audioDuration) : L10n.string("Add Voice"))
                                            .font(AppFont.font(size: 14, weight: .medium))
                                            .foregroundColor(isRecording ? .red : (recordedAudioData != nil ? theme.accent : theme.textPrimary))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .stroke(isRecording ? Color.red.opacity(0.6) : (recordedAudioData != nil ? theme.accent.opacity(0.6) : (isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7"))), lineWidth: 1)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }

                            if let photoData = selectedPhotoData, let uiImage = UIImage(data: photoData) {
                                HStack(spacing: 10) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                    Text(L10n.string("Photo attached"))
                                        .font(AppFont.font(size: 12))
                                        .foregroundColor(theme.textPrimary)
                                    Spacer()
                                    Button(action: { selectedPhotoData = nil }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(theme.textSecondary)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                )
                            }

                            if recordedAudioData != nil {
                                HStack(spacing: 10) {
                                    Image(systemName: "waveform")
                                        .foregroundColor(theme.accent)
                                    Text("\(L10n.string("Voice")) (\(formatDuration(audioDuration)))")
                                        .font(AppFont.font(size: 12))
                                        .foregroundColor(theme.textPrimary)
                                    Spacer()
                                    Button(action: {
                                        recordedAudioData = nil
                                        audioDuration = 0
                                    }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(theme.textSecondary)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                )
                            }
                        }

                        // Clear all details button at bottom
                        Button(action: {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            dismissKeyboard()
                            selectedTags.removeAll()
                            note = ""
                            selectedPhotoData = nil
                            recordedAudioData = nil
                            audioDuration = 0
                        }) {
                            Text(L10n.string("Clear all"))
                                .font(AppFont.font(size: 14, weight: .medium))
                                .foregroundColor(hasAnyDetails ? Color.red.opacity(0.88) : theme.textSecondary.opacity(0.5))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(isDark ? Color(hex: "242B27").opacity(0.6) : Color(hex: "FFFDF9").opacity(0.8))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(hasAnyDetails ? Color.red.opacity(0.28) : (isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7")).opacity(0.5), lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(!hasAnyDetails)
                    }
                    .padding(20)
                    .contentShape(Rectangle())
                    .onTapGesture { dismissKeyboard() }
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(L10n.string("Add Details"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("Done")) { dismiss() }
                        .font(AppFont.font(size: 16, weight: .semibold))
                }
            }
        }
        .confirmationDialog(L10n.string("Add Photo or GIF"), isPresented: $showingPhotoOptions, titleVisibility: .visible) {
            Button(L10n.string("📷 Take Photo")) {
                showingCamera = true
            }
            Button(L10n.string("🖼️ Photo or GIF from Gallery")) {
                showingGallery = true
            }
            Button(L10n.string("Cancel"), role: .cancel) { }
        }
        .sheet(isPresented: $showingCamera) {
            CameraView(selectedImageData: $selectedPhotoData)
        }
        .sheet(isPresented: $showingGallery) {
            PhotoPickerView(selectedImageData: $selectedPhotoData)
        }
    }
}


// MARK: - Human Breath Sound Styles & Multi-Formant Vocal-Tract Synthesizer

enum HumanBreathSoundStyle: String, CaseIterable, Identifiable {
    case nasal
    case whisper
    case deep
    case off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nasal: return "Nasal"
        case .whisper: return "Whisper"
        case .deep: return "Deep"
        case .off: return "Off"
        }
    }
}

private struct BiquadBandPass {
    private var b0: Float = 0
    private var b2: Float = 0
    private var a1: Float = 0
    private var a2: Float = 0
    private var x1: Float = 0
    private var x2: Float = 0
    private var y1: Float = 0
    private var y2: Float = 0

    mutating func configure(centerFreq: Float, q: Float, sampleRate: Float) {
        let clampedFreq = max(320.0, min(centerFreq, sampleRate * 0.42))
        let w0 = 2.0 * Float.pi * clampedFreq / sampleRate
        let alpha = sin(w0) / (2.0 * max(q, 0.5))
        let cosW0 = cos(w0)
        let invA0 = 1.0 / (1.0 + alpha)

        // Constant 0 dB peak gain band-pass filter
        b0 = alpha * invA0
        b2 = -alpha * invA0
        a1 = (-2.0 * cosW0) * invA0
        a2 = (1.0 - alpha) * invA0
    }

    mutating func reset() {
        x1 = 0
        x2 = 0
        y1 = 0
        y2 = 0
    }

    mutating func process(_ x: Float) -> Float {
        let y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1
        x1 = x
        y2 = y1
        y1 = y
        return y
    }
}

final class OceanBreathAudioEngine: ObservableObject {
    private struct RenderState {
        var style: HumanBreathSoundStyle
        var currentPhase: Int = 0
        var phaseElapsed: Float = 0.0
        var currentGain: Float = 0.0
        var rngState: UInt32 = 0x1234_5678
        var hpPrevX: Float = 0.0
        var hpPrevY: Float = 0.0
        var f1 = BiquadBandPass()
        var f2 = BiquadBandPass()
        var f3 = BiquadBandPass()
        var g1: Float = 0.55
        var g2: Float = 0.35
        var g3: Float = 0.18
        var configuredStyle: HumanBreathSoundStyle?
        var configuredPhase: Int = -1
        var sampleRate: Float = 44100.0
    }

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private let stateLock: OSAllocatedUnfairLock<RenderState>

    init() {
        let raw = UserDefaults.standard.string(forKey: "humanBreathSoundStyle") ?? HumanBreathSoundStyle.nasal.rawValue
        let initialStyle = HumanBreathSoundStyle(rawValue: raw) ?? .nasal
        self.stateLock = OSAllocatedUnfairLock(initialState: RenderState(style: initialStyle))
    }

    private static func configureFormants(state: inout RenderState) {
        let sr = state.sampleRate
        switch state.style {
        case .nasal:
            state.f1.configure(centerFreq: 680, q: 4.5, sampleRate: sr)
            state.f2.configure(centerFreq: 1450, q: 5.5, sampleRate: sr)
            state.f3.configure(centerFreq: 2400, q: 6.0, sampleRate: sr)
            state.g1 = 0.55; state.g2 = 0.35; state.g3 = 0.18
        case .whisper:
            if state.currentPhase == 2 {
                // Warm "haaa" exhale sigh
                state.f1.configure(centerFreq: 550, q: 3.8, sampleRate: sr)
                state.f2.configure(centerFreq: 1250, q: 4.5, sampleRate: sr)
                state.f3.configure(centerFreq: 2200, q: 5.5, sampleRate: sr)
                state.g1 = 0.62; state.g2 = 0.38; state.g3 = 0.15
            } else {
                // Airy inhale
                state.f1.configure(centerFreq: 1100, q: 3.5, sampleRate: sr)
                state.f2.configure(centerFreq: 2300, q: 4.5, sampleRate: sr)
                state.f3.configure(centerFreq: 3200, q: 5.0, sampleRate: sr)
                state.g1 = 0.50; state.g2 = 0.42; state.g3 = 0.14
            }
        case .deep:
            state.f1.configure(centerFreq: 420, q: 4.0, sampleRate: sr)
            state.f2.configure(centerFreq: 950, q: 4.8, sampleRate: sr)
            state.f3.configure(centerFreq: 1800, q: 5.5, sampleRate: sr)
            state.g1 = 0.65; state.g2 = 0.35; state.g3 = 0.15
        case .off:
            state.g1 = 0.0; state.g2 = 0.0; state.g3 = 0.0
        }
        state.configuredStyle = state.style
        state.configuredPhase = state.currentPhase
    }

    func start() {
        stop()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers, .allowBluetoothA2DP])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Breath audio session error: \(error)")
        }

        let audioEngine = AVAudioEngine()
        let format = audioEngine.outputNode.inputFormat(forBus: 0)
        let sampleRate = Float(format.sampleRate > 0 ? format.sampleRate : 44100)
        let invSampleRate = 1.0 / sampleRate
        guard let monoFormat = AVAudioFormat(standardFormatWithSampleRate: Double(sampleRate), channels: 1) else { return }

        // 1-pole high-pass at ~320 Hz to eliminate sub-300Hz ocean rumble
        let hpRC: Float = 1.0 / (2.0 * Float.pi * 320.0)
        let hpAlpha: Float = hpRC / (hpRC + invSampleRate)

        stateLock.withLock { state in
            state.sampleRate = sampleRate
            state.phaseElapsed = 0.0
            state.currentGain = 0.0
            state.hpPrevX = 0.0
            state.hpPrevY = 0.0
            state.f1.reset()
            state.f2.reset()
            state.f3.reset()
            Self.configureFormants(state: &state)
        }

        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self = self else { return noErr }
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)

            self.stateLock.withLock { state in
                if state.configuredStyle != state.style || state.configuredPhase != state.currentPhase {
                    Self.configureFormants(state: &state)
                }

                for frame in 0..<Int(frameCount) {
                    let elapsed = state.phaseElapsed
                    state.phaseElapsed += invSampleRate

                    let targetGain: Float
                    if state.style == .off {
                        targetGain = 0.0
                    } else {
                        switch state.currentPhase {
                        case 0: // Breathe in -> natural 2.2s inhale swell within 4s window
                            let inhaleDuration: Float = 2.2
                            if elapsed < inhaleDuration {
                                let u = elapsed / inhaleDuration
                                let swell = powf(sinf(u * Float.pi), 0.85)
                                targetGain = 0.22 * max(0.0, swell)
                            } else {
                                targetGain = 0.0
                            }
                        case 2: // Breathe out -> natural 2.8s exhale sigh within 4s window
                            let exhaleDuration: Float = 2.8
                            if elapsed < exhaleDuration {
                                let u = elapsed / exhaleDuration
                                let onset = min(u / 0.10, 1.0)
                                let decay = cosf(u * Float.pi * 0.5)
                                targetGain = 0.24 * onset * max(0.0, decay)
                            } else {
                                targetGain = 0.0
                            }
                        default: // Hold (phases 1 & 3) -> silent
                            targetGain = 0.0
                        }
                    }

                    state.currentGain += (targetGain - state.currentGain) * 0.0022

                    // Fast xorshift32 white noise in [-1, 1]
                    var x = state.rngState
                    x ^= x << 13
                    x ^= x >> 17
                    x ^= x << 5
                    state.rngState = x
                    let white = (Float(x & 0x00FF_FFFF) / Float(0x0080_0000)) - 1.0

                    // High-pass >320 Hz so zero sub-300Hz rumble passes
                    let hpOut = hpAlpha * (state.hpPrevY + white - state.hpPrevX)
                    state.hpPrevX = white
                    state.hpPrevY = hpOut

                    let vocalOut =
                        state.f1.process(hpOut) * state.g1 +
                        state.f2.process(hpOut) * state.g2 +
                        state.f3.process(hpOut) * state.g3

                    let sample = max(-0.35, min(0.35, vocalOut * state.currentGain))

                    for buf in ablPointer {
                        let ptr = buf.mData?.assumingMemoryBound(to: Float.self)
                        ptr?[frame] = sample
                    }
                }
            }
            return noErr
        }

        audioEngine.attach(node)
        audioEngine.connect(node, to: audioEngine.mainMixerNode, format: monoFormat)
        do {
            try audioEngine.start()
            self.engine = audioEngine
            self.sourceNode = node
        } catch {
            print("Breath audio start error: \(error)")
        }
    }

    func setPhase(_ phaseIndex: Int) {
        stateLock.withLock { state in
            state.currentPhase = phaseIndex
            state.phaseElapsed = 0.0
        }
    }

    func setStyle(_ style: HumanBreathSoundStyle) {
        stateLock.withLock { state in
            state.style = style
        }
    }

    func stop() {
        engine?.stop()
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        if let node = sourceNode {
            engine?.detach(node)
        }
        sourceNode = nil
        engine = nil
        stateLock.withLock { state in
            state.currentGain = 0.0
            state.phaseElapsed = 0.0
        }
    }
}

// MARK: - Wheel Sound Quick-Tester Sheet
private struct WheelSoundQuickTesterSheet: View {
    let isDark: Bool
    let theme: ThemeColors
    @Binding var wheelSoundStyleRaw: String
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Wheel Sound", systemImage: "speaker.wave.2.fill")
                    .font(AppFont.headline(design: .rounded))
                    .foregroundColor(theme.textPrimary)

                Spacer()

                Button("Done") {
                    onDismiss()
                }
                .font(AppFont.subheadline(design: .rounded))
                .fontWeight(.semibold)
                .foregroundColor(theme.accent)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(WheelGearSoundStyle.allCases) { style in
                    let isSelected = wheelSoundStyleRaw == style.rawValue
                    Button {
                        wheelSoundStyleRaw = style.rawValue
                        GearWheelFeedbackEngine.shared.selectSoundStyle(style)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: style.icon)
                                .font(.system(size: 14, weight: .semibold))
                            Text(style.title)
                                .font(.system(.subheadline, design: .rounded))
                                .fontWeight(.semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .padding(.horizontal, 10)
                        .foregroundColor(isSelected ? theme.accent.accessibleForeground : theme.textPrimary)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isSelected ? theme.accent : (isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 16)
        .background(MoodThemeManager.shared.activeBackgroundColor(isDark: isDark).ignoresSafeArea())
    }
}
