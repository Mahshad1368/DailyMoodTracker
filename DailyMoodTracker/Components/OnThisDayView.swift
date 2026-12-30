import AVFoundation
import SwiftUI

struct OnThisDayView: View {
    let memories: [OnThisDayMemory]
    let isDark: Bool
    let onDismissForToday: () -> Void
    let onHideMemory: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var dataManager: DataManager
    @AppStorage("biometricLockEnabled") private var biometricLockEnabled: Bool = false

    @State private var currentIndex: Int = 0
    @State private var isRevealed: Bool = false
    @State private var isPlayingAudio: Bool = false
    @State private var audioPlayer: AVAudioPlayer?
    @State private var audioDelegate: OnThisDayAudioDelegate?
    @State private var originalEntryToShow: MoodEntry? = nil

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var safeIndex: Int {
        min(max(0, currentIndex), max(0, memories.count - 1))
    }

    private var currentMemory: OnThisDayMemory? {
        guard !memories.isEmpty else { return nil }
        return memories[safeIndex]
    }

    private var needsPrivacyReveal: Bool {
        biometricLockEnabled && !isRevealed
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                if let memory = currentMemory {
                    let entry = memory.entry
                    let accent = entry.resolvedMood.spectrumCategory.mutedAccentColor
                    let noteText = WeeklyStoryEngine.personalNoteText(for: entry)

                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 18) {
                            // Anniversary Header + Pager if multiple
                            HStack(alignment: .center) {
                                Text(memory.anniversary.localizedHeadline)
                                    .font(AppFont.title3(weight: .semibold, design: .serif))
                                    .foregroundColor(theme.textPrimary)

                                Spacer()

                                if memories.count > 1 {
                                    HStack(spacing: 8) {
                                        Button {
                                            stopAudioPlayback()
                                            currentIndex = max(0, safeIndex - 1)
                                        } label: {
                                            Image(systemName: "chevron.backward")
                                                .font(.system(size: 12, weight: .semibold))
                                                .frame(width: 28, height: 28)
                                                .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                                        }
                                        .disabled(safeIndex == 0)
                                        .opacity(safeIndex == 0 ? 0.4 : 1)

                                        Text("\(safeIndex + 1)/\(memories.count)")
                                            .font(AppFont.caption(weight: .semibold))
                                            .foregroundColor(theme.textSecondary)

                                        Button {
                                            stopAudioPlayback()
                                            currentIndex = min(memories.count - 1, safeIndex + 1)
                                        } label: {
                                            Image(systemName: "chevron.forward")
                                                .font(.system(size: 12, weight: .semibold))
                                                .frame(width: 28, height: 28)
                                                .background(Circle().fill(theme.textPrimary.opacity(0.08)))
                                        }
                                        .disabled(safeIndex >= memories.count - 1)
                                        .opacity(safeIndex >= memories.count - 1 ? 0.4 : 1)
                                    }
                                    .foregroundColor(theme.textPrimary)
                                }
                            }

                            // Mood + Localized Date & Time
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(accent.opacity(0.16))
                                        .frame(width: 58, height: 58)
                                    MoodEmojiView(emoji: entry.displayEmoji, style: .clay, size: 42)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.resolvedMood.displayName)
                                        .font(AppFont.headline(design: .serif))
                                        .foregroundColor(theme.textPrimary)

                                    Text(entry.formattedDateTime)
                                        .font(AppFont.caption())
                                        .foregroundColor(theme.textSecondary)
                                }
                            }

                            // Memory Content (respecting privacy/app-lock reveal control)
                            if needsPrivacyReveal {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text(L10n.string("This memory is tucked away for privacy. Reveal it when you're ready."))
                                        .font(AppFont.subheadline())
                                        .foregroundColor(theme.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)

                                    Button {
                                        withAnimation(.easeInOut(duration: 0.25)) {
                                            isRevealed = true
                                        }
                                    } label: {
                                        Text(L10n.string("Reveal memory"))
                                            .font(AppFont.subheadline(weight: .semibold))
                                            .foregroundColor(accent.accessibleForeground)
                                            .padding(.horizontal, 18)
                                            .padding(.vertical, 10)
                                            .background(Capsule().fill(accent))
                                    }
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(theme.textPrimary.opacity(0.05))
                                )
                            } else {
                                VStack(alignment: .leading, spacing: 14) {
                                    if entry.hasPhoto {
                                        if let data = entry.resolvedPhotoData,
                                           let uiImage = UIImage(data: data) {
                                            Image(uiImage: uiImage)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 230)
                                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                                            Button {
                                                toggleAudioPlayback(data: audioData)
                                            } label: {
                                                HStack(spacing: 10) {
                                                    Image(systemName: isPlayingAudio ? "pause.circle.fill" : "play.circle.fill")
                                                        .font(.system(size: 28))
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
                                                    RoundedRectangle(cornerRadius: 14)
                                                        .fill(theme.textPrimary.opacity(0.06))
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
                                            .font(AppFont.body(design: .serif))
                                            .foregroundColor(theme.textPrimary)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .padding(14)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(
                                                RoundedRectangle(cornerRadius: 14)
                                                    .fill(theme.textPrimary.opacity(0.05))
                                            )
                                    }

                                    if !entry.tags.isEmpty {
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 8) {
                                                ForEach(entry.tags) { tag in
                                                    HStack(spacing: 5) {
                                                        Text(tag.icon)
                                                            .font(.system(size: 12))
                                                        Text(tag.name)
                                                            .font(AppFont.caption(weight: .medium))
                                                            .foregroundColor(theme.textPrimary)
                                                    }
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 6)
                                                    .background(
                                                        Capsule()
                                                            .fill(tag.pillColor.opacity(isDark ? 0.22 : 0.18))
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Actions
                            VStack(spacing: 10) {
                                Button {
                                    stopAudioPlayback()
                                    originalEntryToShow = entry
                                } label: {
                                    Label(L10n.string("View original entry"), systemImage: "doc.text")
                                        .font(AppFont.subheadline(weight: .semibold))
                                        .foregroundColor(accent.accessibleForeground)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 13)
                                        .background(
                                            RoundedRectangle(cornerRadius: 14)
                                                .fill(accent)
                                        )
                                }

                                HStack(spacing: 10) {
                                    Button {
                                        stopAudioPlayback()
                                        onDismissForToday()
                                        dismiss()
                                    } label: {
                                        Text(L10n.string("Dismiss for today"))
                                            .font(AppFont.caption(weight: .semibold))
                                            .foregroundColor(theme.textPrimary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 11)
                                            .background(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .fill(theme.textPrimary.opacity(0.08))
                                            )
                                    }

                                    Button {
                                        stopAudioPlayback()
                                        onHideMemory(entry.id)
                                        if memories.count <= 1 {
                                            dismiss()
                                        } else if safeIndex >= memories.count - 1 {
                                            currentIndex = max(0, memories.count - 2)
                                        }
                                    } label: {
                                        Text(L10n.string("Hide this memory"))
                                            .font(AppFont.caption(weight: .semibold))
                                            .foregroundColor(theme.textSecondary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 11)
                                            .background(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .fill(theme.textPrimary.opacity(0.05))
                                            )
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }
                        .padding(20)
                    }
                } else {
                    VStack(spacing: 14) {
                        MoodEmojiView(emoji: "🌿", style: .clay, size: 54)
                        Text(L10n.string("No memories for today."))
                            .font(AppFont.subheadline(design: .serif))
                            .foregroundColor(theme.textSecondary)
                    }
                }
            }
            .navigationTitle(L10n.string("On This Day"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) {
                        stopAudioPlayback()
                        dismiss()
                    }
                }
            }
            .onDisappear {
                stopAudioPlayback()
            }
            .sheet(item: $originalEntryToShow) { entry in
                EntryDetailSheet(entry: entry, isDark: isDark) {
                    dataManager.deleteEntry(entry)
                    originalEntryToShow = nil
                    if memories.count <= 1 {
                        dismiss()
                    }
                }
                .environmentObject(dataManager)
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
            let delegate = OnThisDayAudioDelegate {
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
}

private final class OnThisDayAudioDelegate: NSObject, AVAudioPlayerDelegate {
    private let onFinish: () -> Void

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onFinish()
    }
}

struct HiddenMemoriesSheet: View {
    let entries: [MoodEntry]
    @Binding var hiddenIDs: Set<UUID>
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var hiddenEntries: [MoodEntry] {
        entries
            .filter { hiddenIDs.contains($0.id) }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                if hiddenIDs.isEmpty {
                    VStack(spacing: 12) {
                        MoodEmojiView(emoji: "🌿", style: .clay, size: 50)
                        Text(L10n.string("No hidden memories"))
                            .font(AppFont.subheadline(design: .serif))
                            .foregroundColor(theme.textSecondary)
                    }
                } else {
                    List {
                        ForEach(hiddenEntries) { entry in
                            HStack(spacing: 12) {
                                MoodEmojiView(emoji: entry.displayEmoji, style: .clay, size: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.resolvedMood.displayName)
                                        .font(AppFont.subheadline(weight: .semibold))
                                        .foregroundColor(theme.textPrimary)
                                    Text(entry.formattedDateTime)
                                        .font(AppFont.caption())
                                        .foregroundColor(theme.textSecondary)
                                }
                                Spacer()
                                Button(L10n.string("Restore")) {
                                    OnThisDayEngine.unhideMemory(id: entry.id)
                                    hiddenIDs = OnThisDayEngine.hiddenMemoryIDs()
                                }
                                .font(AppFont.caption(weight: .semibold))
                                .buttonStyle(.bordered)
                            }
                            .listRowBackground(Color.clear)
                        }

                        if hiddenEntries.count < hiddenIDs.count {
                            Button(L10n.string("Restore all hidden memories")) {
                                OnThisDayEngine.restoreAllHiddenMemories()
                                hiddenIDs = OnThisDayEngine.hiddenMemoryIDs()
                            }
                            .listRowBackground(Color.clear)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(L10n.string("Hidden Memories"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !hiddenIDs.isEmpty {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(L10n.string("Restore All")) {
                            OnThisDayEngine.restoreAllHiddenMemories()
                            hiddenIDs = OnThisDayEngine.hiddenMemoryIDs()
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.string("Done")) { dismiss() }
                }
            }
        }
    }
}
