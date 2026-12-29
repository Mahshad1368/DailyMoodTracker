//
//  FutureLetterViews.swift
//  DailyMoodTracker
//
//  UI for "Letters to My Future Self": Mood Garden card, Compose sheet with
//  reliable keyboard dismissal & single-tap Seal, animated Envelope reveal,
//  and Past Letters archive.
//

import SwiftUI

// MARK: - Mood Garden Card
struct FutureLetterGardenCard: View {
    let entries: [MoodEntry]
    let isDark: Bool

    @ObservedObject private var store = FutureLetterStore.shared
    @State private var showingWriteSheet = false
    @State private var showingOpenSheet = false
    @State private var showingArchiveSheet = false
    @State private var pulseEnvelope = false

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var calendar: Calendar {
        AppLanguage.currentCalendar
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Card Header
            HStack(spacing: 8) {
                Text("💌")
                    .font(.system(size: 20))
                Text(L10n.string("Letters to My Future Self"))
                    .font(AppFont.subheadline(design: .serif))
                    .fontWeight(.semibold)
                    .foregroundColor(theme.textPrimary)

                Spacer()

                if !store.archivedLetters.isEmpty {
                    Button {
                        showingArchiveSheet = true
                    } label: {
                        Text(L10n.format("Past (%lld)", store.archivedLetters.count))
                            .font(AppFont.caption2(weight: .semibold, design: .rounded))
                            .foregroundColor(theme.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(theme.accent.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let letter = store.activeLetter {
                let completed = store.completedDays(for: letter, entries: entries, calendar: calendar)
                let remaining = store.remainingDays(for: letter, entries: entries, calendar: calendar)
                let ready = store.isReadyToOpen(letter, entries: entries, calendar: calendar)

                if letter.openedAt != nil {
                    // Opened active letter
                    openedSummaryView(letter: letter)
                } else if ready {
                    // Ready to unlock!
                    readyToOpenView(letter: letter)
                } else {
                    // Waiting with humane non-resetting progress
                    waitingView(letter: letter, completed: completed, remaining: remaining)
                }
            } else {
                // Empty state: invite user to write a letter
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.string("Write a kind note to yourself and choose how many check-in days will unlock it."))
                        .font(AppFont.caption(design: .rounded))
                        .foregroundColor(theme.textSecondary)

                    Button {
                        showingWriteSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.pencil")
                            Text(L10n.string("Write a letter"))
                        }
                        .font(AppFont.subheadline(weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundColor(theme.accent.accessibleForeground)
                        .background(RoundedRectangle(cornerRadius: 11).fill(theme.accent))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill((isDark ? Color.white : Color.black).opacity(0.05))
        )
        .sheet(isPresented: $showingWriteSheet) {
            WriteFutureLetterSheet(isDark: isDark)
        }
        .sheet(isPresented: $showingOpenSheet) {
            if let letter = store.activeLetter {
                OpenFutureLetterSheet(
                    letter: letter,
                    entries: entries,
                    isDark: isDark,
                    onWriteNext: {
                        showingOpenSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showingWriteSheet = true
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showingArchiveSheet) {
            FutureLettersArchiveSheet(letters: store.archivedLetters, isDark: isDark)
        }
    }

    private func waitingView(letter: FutureLetter, completed: Int, remaining: Int) -> some View {
        let fraction = min(1.0, max(0.0, Double(completed) / Double(max(1, letter.targetDays))))
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.string("Your letter is waiting for you."))
                .font(AppFont.subheadline(weight: .semibold, design: .rounded))
                .foregroundColor(theme.textPrimary)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill((isDark ? Color.white : Color.black).opacity(0.09))
                    Capsule()
                        .fill(theme.accent)
                        .frame(width: max(8, geo.size.width * fraction))
                }
            }
            .frame(height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.format("%lld of %lld days completed.", min(completed, letter.targetDays), letter.targetDays))
                    .font(AppFont.caption(weight: .semibold, design: .rounded))
                    .foregroundColor(theme.accent)

                Text(
                    remaining == 1
                        ? L10n.string("1 more day to unlock your letter.")
                        : L10n.format("%lld more days to unlock your letter.", remaining)
                )
                .font(AppFont.caption(design: .rounded))
                .foregroundColor(theme.textSecondary)

                Text(L10n.string("Missing a day never resets your progress."))
                    .font(AppFont.caption2(design: .rounded))
                    .foregroundColor(theme.textSecondary.opacity(0.8))
                    .padding(.top, 2)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(theme.accent.opacity(0.09)))
    }

    private func readyToOpenView(letter: FutureLetter) -> some View {
        VStack(spacing: 10) {
            Text("✉️✨")
                .font(.system(size: 38))
                .scaleEffect(pulseEnvelope ? 1.07 : 1.0)
                .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: pulseEnvelope)
                .onAppear { pulseEnvelope = true }

            Text(L10n.string("Your letter is ready to open!"))
                .font(AppFont.subheadline(weight: .semibold, design: .rounded))
                .foregroundColor(theme.textPrimary)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                showingOpenSheet = true
            } label: {
                Text(L10n.string("Open Your Letter"))
                    .font(AppFont.subheadline(weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundColor(theme.accent.accessibleForeground)
                    .background(RoundedRectangle(cornerRadius: 11).fill(theme.accent))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(theme.accent.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.accent.opacity(0.45), lineWidth: 1))
        )
    }

    private func openedSummaryView(letter: FutureLetter) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("“\(letter.body)”")
                .font(AppFont.subheadline(design: .serif))
                .foregroundColor(theme.textPrimary)
                .lineLimit(3)

            HStack(spacing: 8) {
                Button {
                    showingOpenSheet = true
                } label: {
                    Text(L10n.string("Read Full Letter"))
                        .font(AppFont.caption(weight: .semibold, design: .rounded))
                        .foregroundColor(theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 9).fill(theme.accent.opacity(0.14)))
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    store.archiveOpenedActiveLetter()
                    showingWriteSheet = true
                } label: {
                    Text(L10n.string("Write Next Letter"))
                        .font(AppFont.caption(weight: .semibold, design: .rounded))
                        .foregroundColor(theme.accent.accessibleForeground)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 9).fill(theme.accent))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(theme.accent.opacity(0.10)))
    }
}

// MARK: - Compose Sheet (Reliable Keyboard Dismissal + Single-Tap Seal)
struct WriteFutureLetterSheet: View {
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = FutureLetterStore.shared
    @State private var draft: String = ""
    @State private var selectedMilestone: FutureLetterMilestone = .twentyOne
    @FocusState private var isEditorFocused: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L10n.string("Write something honest and kind for your future self. Your progress counts check-in days and never resets if you miss a day."))
                            .font(AppFont.caption(design: .rounded))
                            .foregroundColor(theme.textSecondary)

                        // Letter Editor
                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $draft)
                                .focused($isEditorFocused)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 150)
                                .font(AppFont.body(design: .serif))
                                .foregroundColor(theme.textPrimary)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill((isDark ? Color.white : Color.black).opacity(0.06))
                                )

                            if draft.isEmpty {
                                Text(L10n.string("Dear future me..."))
                                    .font(AppFont.body(design: .serif))
                                    .foregroundColor(theme.textSecondary.opacity(0.65))
                                    .padding(.horizontal, 17)
                                    .padding(.vertical, 20)
                                    .allowsHitTesting(false)
                            }
                        }

                        // Milestone Picker
                        Text(L10n.string("Unlock after"))
                            .font(AppFont.subheadline(weight: .semibold, design: .rounded))
                            .foregroundColor(theme.textPrimary)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(FutureLetterMilestone.allCases) { milestone in
                                let isSelected = selectedMilestone == milestone
                                Button {
                                    isEditorFocused = false
                                    selectedMilestone = milestone
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(milestone.emoji)
                                            .font(.system(size: 20))
                                        Text(milestone.title)
                                            .font(AppFont.caption(weight: .semibold, design: .rounded))
                                            .foregroundColor(isSelected ? theme.accent.accessibleForeground : theme.textPrimary)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 11)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(isSelected ? theme.accent : (isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(18)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(L10n.string("Write a Letter"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.string("Cancel")) {
                        isEditorFocused = false
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("Seal")) {
                        isEditorFocused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        store.sealNewLetter(body: trimmedDraft, milestone: selectedMilestone)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(trimmedDraft.isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L10n.string("Done")) {
                        isEditorFocused = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Envelope Reveal & Period Emotion Summary Sheet
struct OpenFutureLetterSheet: View {
    let letter: FutureLetter
    let entries: [MoodEntry]
    let isDark: Bool
    let onWriteNext: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var store = FutureLetterStore.shared
    @State private var isEnvelopeOpened: Bool

    init(letter: FutureLetter, entries: [MoodEntry], isDark: Bool, onWriteNext: @escaping () -> Void) {
        self.letter = letter
        self.entries = entries
        self.isDark = isDark
        self.onWriteNext = onWriteNext
        _isEnvelopeOpened = State(initialValue: letter.openedAt != nil)
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var currentLetter: FutureLetter {
        store.activeLetter?.id == letter.id ? (store.activeLetter ?? letter) : letter
    }

    private var formattedWrittenDate: String {
        let df = DateFormatter()
        df.calendar = AppLanguage.currentCalendar
        df.locale = AppLanguage.currentLocale
        df.dateStyle = .long
        df.timeStyle = .none
        return df.string(from: currentLetter.createdAt)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                if !isEnvelopeOpened {
                    // Sealed envelope stage
                    VStack(spacing: 20) {
                        Spacer()

                        Button {
                            revealLetter()
                        } label: {
                            VStack(spacing: 14) {
                                Text("💌")
                                    .font(.system(size: 86))
                                Text(L10n.string("Tap to open your letter"))
                                    .font(AppFont.headline(design: .serif))
                                    .foregroundColor(theme.textPrimary)
                                Text(L10n.format("Written on %@", formattedWrittenDate))
                                    .font(AppFont.caption(design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                            }
                            .padding(32)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 22)
                                    .fill(theme.accent.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(theme.accent.opacity(0.45), lineWidth: 1.2))
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 24)

                        Spacer()
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                } else {
                    // Opened letter + dominant emotions during the milestone
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 18) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(L10n.format("Written on %@", formattedWrittenDate))
                                    .font(AppFont.caption(weight: .semibold, design: .rounded))
                                    .foregroundColor(theme.accent)

                                Text("“\(currentLetter.body)”")
                                    .font(AppFont.title3(design: .serif))
                                    .foregroundColor(theme.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(18)
                            .background(
                                RoundedRectangle(cornerRadius: 18)
                                    .fill((isDark ? Color.white : Color.black).opacity(0.055))
                            )

                            let snapshots = currentLetter.moodSnapshots.isEmpty
                                ? store.dominantMoodSnapshots(for: currentLetter, entries: entries, calendar: AppLanguage.currentCalendar)
                                : currentLetter.moodSnapshots

                            if !snapshots.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(L10n.format("Your emotions over these %lld days", currentLetter.targetDays))
                                        .font(AppFont.subheadline(design: .serif))
                                        .fontWeight(.semibold)
                                        .foregroundColor(theme.textPrimary)

                                    HStack(spacing: 8) {
                                        ForEach(snapshots, id: \.categoryRaw) { snap in
                                            HStack(spacing: 5) {
                                                Text(snap.category.emoji)
                                                Text("\(snap.category.displayName) \(snap.percentage)%")
                                                    .font(AppFont.caption(weight: .semibold, design: .rounded))
                                                    .foregroundColor(theme.textPrimary)
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .background(
                                                Capsule()
                                                    .fill(snap.category.mutedAccentColor.opacity(0.22))
                                            )
                                        }
                                    }
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill((isDark ? Color.white : Color.black).opacity(0.045))
                                )
                            }

                            Button {
                                store.archiveOpenedActiveLetter()
                                onWriteNext()
                            } label: {
                                Text(L10n.string("Write Next Letter"))
                                    .font(AppFont.headline(weight: .semibold, design: .rounded))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .foregroundColor(theme.accent.accessibleForeground)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(theme.accent))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(20)
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .navigationTitle(L10n.string("Letter to Future Self"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("Done")) { dismiss() }
                }
            }
        }
    }

    private func revealLetter() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.openActiveLetter(entries: entries, calendar: AppLanguage.currentCalendar)
        if reduceMotion {
            isEnvelopeOpened = true
        } else {
            withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) {
                isEnvelopeOpened = true
            }
        }
    }
}

// MARK: - Past Letters Archive Sheet
struct FutureLettersArchiveSheet: View {
    let letters: [FutureLetter]
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private func formatDate(_ date: Date) -> String {
        let df = DateFormatter()
        df.calendar = AppLanguage.currentCalendar
        df.locale = AppLanguage.currentLocale
        df.dateStyle = .medium
        df.timeStyle = .none
        return df.string(from: date)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(letters) { letter in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(formatDate(letter.createdAt))
                                        .font(AppFont.caption(weight: .semibold, design: .rounded))
                                        .foregroundColor(theme.accent)
                                    Spacer()
                                    Text(L10n.format("%lld days", letter.targetDays))
                                        .font(AppFont.caption2(weight: .semibold, design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                }

                                Text("“\(letter.body)”")
                                    .font(AppFont.subheadline(design: .serif))
                                    .foregroundColor(theme.textPrimary)

                                if !letter.moodSnapshots.isEmpty {
                                    HStack(spacing: 6) {
                                        ForEach(letter.moodSnapshots, id: \.categoryRaw) { snap in
                                            Text("\(snap.category.emoji) \(snap.percentage)%")
                                                .font(AppFont.caption2(weight: .medium, design: .rounded))
                                                .foregroundColor(theme.textSecondary)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(Capsule().fill(snap.category.mutedAccentColor.opacity(0.18)))
                                        }
                                    }
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill((isDark ? Color.white : Color.black).opacity(0.05))
                            )
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle(L10n.string("Past Letters"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string("Done")) { dismiss() }
                }
            }
        }
    }
}
