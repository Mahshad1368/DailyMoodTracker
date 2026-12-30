//
//  SettingsView.swift
//  DailyMoodTracker
//
//  App settings and preferences - No statistics, only configuration
//

import StoreKit
import SwiftUI
import UserNotifications
import PhotosUI

struct SettingsView: View {
    @EnvironmentObject var dataManager: DataManager
    @EnvironmentObject var notificationManager: NotificationManager
    @Environment(\.dismiss) var dismiss
    @AppStorage("darkModeEnabled") private var isDarkMode: Bool = true
    @State private var showingSpectrumCustomizer = false
    @AppStorage("biometricLockEnabled") private var biometricLockEnabled: Bool = false
    @AppStorage(OnThisDayEngine.enabledKey) private var onThisDayEnabled: Bool = true
    @State private var showingHiddenMemoriesSheet = false
    @State private var hiddenMemoryIDs: Set<UUID> = OnThisDayEngine.hiddenMemoryIDs()
    @AppStorage(GearWheelFeedbackEngine.soundStyleKey) private var wheelSoundStyleRaw: String = WheelGearSoundStyle.bubble.rawValue
    @AppStorage(AppLanguage.storageKey) private var appLanguageRaw: String = AppLanguage.defaultCode

    // User preferences
    @State private var userName: String = UserDefaults.standard.string(forKey: "userName") ?? "User"
    @State private var dailyReminderEnabled: Bool = UserDefaults.standard.bool(forKey: "dailyReminderEnabled")
    @State private var reminderTime: Date = {
        if let savedTime = UserDefaults.standard.object(forKey: "reminderTime") as? Date {
            return savedTime
        }
        var components = DateComponents()
        components.hour = 20 // 8 PM default
        components.minute = 0
        return Calendar.current.date(from: components) ?? Date()
    }()
    @State private var appearanceMode: AppearanceMode = {
        let isDark = UserDefaults.standard.object(forKey: "darkModeEnabled") as? Bool ?? true
        return isDark ? .dark : .light
    }()

    enum AppearanceMode: String, CaseIterable {
        case light = "Light"
        case dark = "Dark"
    }

    @ObservedObject private var themeManager = MoodThemeManager.shared
    private var theme: ThemeColors {
        isDarkMode ? Color.darkTheme : Color.lightTheme
    }
    private var activeAccent: Color {
        themeManager.activeAccent(isDark: isDarkMode)
    }

    // Profile picture
    @State private var profilePictureData: Data? = UserDefaults.standard.data(forKey: "profilePicture")
    @State private var selectedPhotoItem: PhotosPickerItem?

    // Alerts & Sheets
    @State private var showingDeleteAlert = false
    @State private var showingExportSheet = false
    @State private var showingBiometricAlert = false
    @State private var biometricAlertMessage = ""

    var body: some View {
        ZStack {
            // Dynamic theme gradient background
            DarkThemeBackground(isDark: isDarkMode)

            VStack(spacing: 0) {
                // Pinned Header
                HStack(spacing: 6) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "chevron.backward")
                            .font(.headline)
                            .foregroundColor(theme.textPrimary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }

                    Text("Settings")
                        .font(AppFont.title2(design: .rounded))
                        .fontWeight(.bold)
                        .foregroundColor(theme.textPrimary)

                    Spacer()
                }
                .padding(.leading, 8)
                .padding(.trailing, 18)
                .padding(.top, 4)

                ScrollView {
                    VStack(spacing: 12) {

                    // Compact User Profile Section (horizontal)
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        HStack(spacing: 14) {
                            // Profile Picture (64x64)
                            ZStack(alignment: .topTrailing) {
                                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                    ZStack {
                                        if let profilePictureData = profilePictureData,
                                           let uiImage = UIImage(data: profilePictureData) {
                                            Image(uiImage: uiImage)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 64, height: 64)
                                                .clipShape(Circle())
                                                .overlay(
                                                    Circle()
                                                        .stroke((isDarkMode ? Color.white : Color.gray).opacity(0.3), lineWidth: 2)
                                                )
                                        } else {
                                            Circle()
                                                .fill((isDarkMode ? Color.white : Color.gray).opacity(0.1))
                                                .frame(width: 64, height: 64)
                                                .overlay(
                                                    Text("👤")
                                                        .font(.system(size: 30))
                                                )
                                        }

                                        // Camera icon overlay
                                        VStack {
                                            Spacer()
                                            HStack {
                                                Spacer()
                                                Image(systemName: "camera.fill")
                                                    .font(.system(size: 11))
                                                    .foregroundColor(.white)
                                                    .padding(5)
                                                    .background(Circle().fill(theme.accent))
                                            }
                                        }
                                        .frame(width: 64, height: 64)
                                    }
                                }
                                .onChange(of: selectedPhotoItem) { newItem in
                                    Task {
                                        if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                            profilePictureData = data
                                            UserDefaults.standard.set(data, forKey: "profilePicture")
                                        }
                                    }
                                }

                                // Delete button - only show when profile photo exists
                                if profilePictureData != nil {
                                    Button(action: {
                                        profilePictureData = nil
                                        UserDefaults.standard.removeObject(forKey: "profilePicture")
                                        selectedPhotoItem = nil
                                    }) {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 20))
                                            .foregroundColor(.red)
                                            .background(Circle().fill(Color.white).frame(width: 14, height: 14))
                                    }
                                    .offset(x: 5, y: -5)
                                }
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Your Name")
                                    .font(AppFont.caption(design: .rounded))
                                    .foregroundColor(theme.textSecondary)

                                TextField("Enter your name", text: $userName)
                                    .textFieldStyle(.plain)
                                    .font(AppFont.subheadline(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .background((isDarkMode ? Color.white : Color.gray).opacity(0.1))
                                    .cornerRadius(10)
                                    .onChange(of: userName) { newValue in
                                        UserDefaults.standard.set(newValue, forKey: "userName")
                                    }
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // Wheel Sound Picker (compact single row)
                    DarkThemeCard(padding: 12, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 8) {
                            sectionHeader(
                                title: "Wheel Sound",
                                systemImage: "speaker.wave.2.fill",
                                tint: SpectrumMoodCategory.calm.mutedAccentColor
                            )

                            HStack(spacing: 6) {
                                ForEach(WheelGearSoundStyle.allCases) { style in
                                    let isSelected = wheelSoundStyleRaw == style.rawValue
                                    Button {
                                        wheelSoundStyleRaw = style.rawValue
                                        GearWheelFeedbackEngine.shared.selectSoundStyle(style)
                                    } label: {
                                        VStack(spacing: 3) {
                                            Image(systemName: style.icon)
                                                .font(.system(size: 13, weight: .semibold))
                                            Text(style.title)
                                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.7)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .padding(.horizontal, 4)
                                        .foregroundColor(isSelected ? activeAccent.accessibleForeground : theme.textPrimary)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9)
                                                .fill(isSelected ? activeAccent : (isDarkMode ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // In-App Language Picker (English, Deutsch, فارسی)
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader(
                                title: "Language",
                                systemImage: "globe",
                                tint: SpectrumMoodCategory.sad.mutedAccentColor
                            )

                            HStack(spacing: 8) {
                                ForEach(AppLanguage.allCases) { lang in
                                    let isSelected = appLanguageRaw == lang.rawValue
                                    Button {
                                        appLanguageRaw = lang.rawValue
                                    } label: {
                                        Text(lang.shortCode)
                                            .font(AppFont.caption(design: .rounded))
                                            .fontWeight(.semibold)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .foregroundColor(isSelected ? activeAccent.accessibleForeground : theme.textPrimary)
                                            .background(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .fill(isSelected ? activeAccent : (isDarkMode ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // Notifications Section
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 11) {
                            sectionHeader(
                                title: "Notifications",
                                systemImage: "bell.fill",
                                tint: SpectrumMoodCategory.amazing.mutedAccentColor
                            )

                            // Daily Reminder Toggle
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Daily Reminder")
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)

                                    Text("Get reminded to log your mood")
                                        .font(AppFont.caption(design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                }

                                Spacer()

                                Toggle("", isOn: $dailyReminderEnabled)
                                    .labelsHidden()
                                    .tint(activeAccent)
                                    .onChange(of: dailyReminderEnabled) { newValue in
                                        UserDefaults.standard.set(newValue, forKey: "dailyReminderEnabled")
                                        if newValue {
                                            requestNotificationPermission()
                                            scheduleDailyNotification(at: reminderTime)
                                        } else {
                                            cancelDailyNotification()
                                        }
                                        WatchConnectivityManager.shared.syncContextToWatch()
                                    }
                            }

                            // Reminder Time Picker
                            if dailyReminderEnabled {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Reminder Time")
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)

                                    DatePicker(
                                        "",
                                        selection: $reminderTime,
                                        displayedComponents: .hourAndMinute
                                    )
                                    .datePickerStyle(.compact)
                                    .labelsHidden()
                                    .colorScheme(.dark)
                                    .onChange(of: reminderTime) { newValue in
                                        UserDefaults.standard.set(newValue, forKey: "reminderTime")
                                        if dailyReminderEnabled {
                                            scheduleDailyNotification(at: newValue)
                                        }
                                        WatchConnectivityManager.shared.syncContextToWatch()
                                    }
                                }
                                .padding(.top, 8)

                                #if DEBUG
                                // Test Notification Button (Debug Only)
                                Button(action: {
                                    notificationManager.sendTestNotification()
                                }) {
                                    HStack {
                                        Image(systemName: "bell.badge")
                                            .foregroundColor(activeAccent)
                                        Text("Send Test Notification")
                                            .font(.system(.subheadline, design: .rounded))
                                            .foregroundColor(theme.textPrimary)
                                        Spacer()
                                        Text("5s")
                                            .font(AppFont.caption())
                                            .foregroundColor(theme.textSecondary)
                                    }
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 16)
                                    .background(activeAccent.opacity(0.12))
                                    .cornerRadius(12)
                                }
                                .buttonStyle(.plain)
                                .padding(.top, 8)
                                #endif
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // Appearance Section (compact inline Light/Dark)
                    DarkThemeCard(padding: 12, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                sectionHeader(
                                    title: "Appearance",
                                    systemImage: "paintbrush.fill",
                                    tint: SpectrumMoodCategory.happy.mutedAccentColor
                                )

                                Spacer()

                                HStack(spacing: 4) {
                                    ForEach(AppearanceMode.allCases, id: \.self) { mode in
                                        let isSelected = appearanceMode == mode
                                        Button {
                                            appearanceMode = mode
                                            UserDefaults.standard.set(mode == .dark, forKey: "darkModeEnabled")
                                            isDarkMode = (mode == .dark)
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: mode == .light ? "sun.max.fill" : "moon.fill")
                                                    .font(.system(size: 12, weight: .semibold))
                                                Text(L10n.string(String.LocalizationValue(mode.rawValue)))
                                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .foregroundColor(isSelected ? activeAccent.accessibleForeground : theme.textSecondary)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .fill(isSelected ? activeAccent : Color.clear)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(3)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill((isDarkMode ? Color.white : Color.black).opacity(0.08))
                                )
                            }

                            Button(action: { showingSpectrumCustomizer = true }) {
                                HStack {
                                    Image(systemName: "paintpalette.fill")
                                        .font(.system(size: 13))
                                        .foregroundColor(activeAccent)
                                    Text("Customize Mood Spectrum Colors")
                                        .font(.system(.caption, design: .rounded))
                                        .fontWeight(.medium)
                                        .foregroundColor(theme.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.forward")
                                        .font(.caption2)
                                        .foregroundColor(theme.textSecondary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill((isDarkMode ? Color.white : Color.gray).opacity(0.08))
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 18)

                    // Data Management Section
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 11) {
                            sectionHeader(
                                title: "Data Management",
                                systemImage: "externaldrive.fill",
                                tint: SpectrumMoodCategory.anxious.mutedAccentColor
                            )

                            // Cloud Sync Status & Manual Trigger
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L10n.string("iCloud Private Sync"))
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)

                                    Text(dataManager.syncStatusText)
                                        .font(AppFont.caption(design: .rounded))
                                        .foregroundColor(theme.textSecondary)

                                    Text(L10n.string("Stored only in your personal iCloud. We cannot read your data."))
                                        .font(AppFont.caption2(design: .rounded))
                                        .foregroundColor(theme.textSecondary.opacity(0.85))
                                }

                                Spacer()

                                Button(action: {
                                    dataManager.syncWithCloud()
                                }) {
                                    if dataManager.isSyncing {
                                        ProgressView()
                                            .scaleEffect(0.8)
                                    } else {
                                        Label("Sync", systemImage: "icloud.and.arrow.up")
                                            .font(AppFont.caption(design: .rounded))
                                            .fontWeight(.semibold)
                                            .foregroundColor(activeAccent)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(activeAccent.opacity(0.15)))
                                    }
                                }
                                .disabled(dataManager.isSyncing)
                            }

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Biometric App Lock Toggle (Face ID / Touch ID / Passcode)
                            let biometry = BiometricAuthManager.shared.currentBiometryKind()
                            Toggle(isOn: Binding(
                                get: { biometricLockEnabled },
                                set: { newValue in
                                    if newValue {
                                        BiometricAuthManager.shared.authenticate(
                                            reason: L10n.string("Verify your identity to enable App Lock")
                                        ) { result in
                                            switch result {
                                            case .success:
                                                biometricLockEnabled = true
                                            case .failure(let error):
                                                biometricLockEnabled = false
                                                biometricAlertMessage = error.localizedDescription
                                                showingBiometricAlert = true
                                            }
                                        }
                                    } else {
                                        biometricLockEnabled = false
                                    }
                                }
                            )) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(biometry.settingsTitle)
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)

                                    Text(L10n.string("Require authentication when opening MoodFlex"))
                                        .font(AppFont.caption(design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                }
                            }
                            .tint(activeAccent)

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // On This Day Toggle
                            Toggle(isOn: $onThisDayEnabled) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.string("On This Day"))
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)

                                    Text(L10n.string("Surface past memories from 1 month and 1+ years ago"))
                                        .font(AppFont.caption(design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                }
                            }
                            .tint(activeAccent)

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Hidden Memories Management
                            Button {
                                hiddenMemoryIDs = OnThisDayEngine.hiddenMemoryIDs()
                                showingHiddenMemoriesSheet = true
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(L10n.string("Hidden Memories"))
                                            .font(AppFont.subheadline(design: .rounded))
                                            .foregroundColor(theme.textPrimary)

                                        Text(
                                            hiddenMemoryIDs.isEmpty
                                                ? L10n.string("No hidden memories")
                                                : L10n.format("%lld hidden", hiddenMemoryIDs.count)
                                        )
                                        .font(AppFont.caption(design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.forward")
                                        .foregroundColor(theme.textSecondary)
                                }
                            }

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Export Data Button (PDF, CSV, Text)
                            Button(action: { showingExportSheet = true }) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Export Data")
                                            .font(AppFont.subheadline(design: .rounded))
                                            .foregroundColor(theme.textPrimary)

                                        Text(L10n.string("PDF, CSV, or Text"))
                                            .font(AppFont.caption(design: .rounded))
                                            .foregroundColor(theme.textSecondary)
                                    }

                                    Spacer()

                                    Image(systemName: "square.and.arrow.up")
                                        .foregroundColor(activeAccent)
                                }
                            }

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Delete All Data Button
                            Button(action: { showingDeleteAlert = true }) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Delete All Data")
                                            .font(AppFont.subheadline(design: .rounded))
                                            .foregroundColor(.red.opacity(0.9))

                                        Text("Permanently remove all entries")
                                            .font(AppFont.caption(design: .rounded))
                                            .foregroundColor(theme.textSecondary)
                                    }

                                    Spacer()

                                    Image(systemName: "trash")
                                        .foregroundColor(.red.opacity(0.7))
                                }
                            }

                            #if DEBUG
                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Insert Mock Data Button (Debug Only)
                            Button(action: insertMockData) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Insert Mock Data")
                                            .font(AppFont.subheadline(design: .rounded))
                                            .foregroundColor(theme.accent)

                                        Text("Add 3 months of test entries (debug)")
                                            .font(AppFont.caption(design: .rounded))
                                            .foregroundColor(theme.textSecondary)
                                    }

                                    Spacer()

                                    Image(systemName: "wand.and.stars")
                                        .foregroundColor(theme.accent)
                                }
                            }

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Reset Onboarding Button (Debug Only)
                            Button(action: resetOnboarding) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Reset Onboarding")
                                            .font(AppFont.subheadline(design: .rounded))
                                            .foregroundColor(theme.accent)

                                        Text("View onboarding pages again (debug)")
                                            .font(AppFont.caption(design: .rounded))
                                            .foregroundColor(theme.textSecondary)
                                    }

                                    Spacer()

                                    Image(systemName: "arrow.counterclockwise")
                                        .foregroundColor(theme.accent)
                                }
                            }
                            #endif
                        }
                    }
                    .padding(.horizontal, 18)

                    // About Section
                    DarkThemeCard(padding: 14, isDark: isDarkMode) {
                        VStack(alignment: .leading, spacing: 11) {
                            sectionHeader(
                                title: "About",
                                systemImage: "info.circle.fill",
                                tint: SpectrumMoodCategory.neutral.mutedAccentColor
                            )

                            // Version
                            HStack {
                                Text("Version")
                                    .font(AppFont.subheadline(design: .rounded))
                                    .foregroundColor(theme.textPrimary)

                                Spacer()

                                Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0")
                                    .font(AppFont.subheadline(design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                            }

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Privacy Policy
                            Button(action: {
                                if let url = URL(string: "https://mahshad1368.github.io/DailyMoodTracker/privacy-policy.html") {
                                    UIApplication.shared.open(url)
                                }
                            }) {
                                HStack {
                                    Text("Privacy Policy")
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)

                                    Spacer()

                                    Image(systemName: "chevron.forward")
                                        .foregroundColor(theme.textSecondary)
                                }
                            }

                            Divider()
                                .background((isDarkMode ? Color.white : Color.gray).opacity(0.2))

                            // Rate App
                            Button(action: {
                                if let scene = UIApplication.shared.connectedScenes
                                    .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene {
                                    SKStoreReviewController.requestReview(in: scene)
                                }
                            }) {
                                HStack {
                                    Text("Rate This App")
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)

                                    Spacer()

                                    Image(systemName: "star.fill")
                                        .foregroundColor(Color(hex: "FFD93D"))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.bottom, 24)
            }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            hiddenMemoryIDs = OnThisDayEngine.hiddenMemoryIDs()
        }
        .sheet(isPresented: $showingHiddenMemoriesSheet) {
            HiddenMemoriesSheet(
                entries: dataManager.entries,
                hiddenIDs: $hiddenMemoryIDs,
                isDark: isDarkMode
            )
        }
        .background(InteractivePopGestureEnabler())
        .simultaneousGesture(
            DragGesture(minimumDistance: 20, coordinateSpace: .local)
                .onEnded { value in
                    if value.startLocation.x < 32 && value.translation.width > 55 && abs(value.translation.height) < 80 {
                        dismiss()
                    }
                }
        )
        .alert("Delete All Data?", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                dataManager.deleteAllEntries()
                FutureLetterStore.shared.deleteAllLetters()
            }
        } message: {
            Text("This will permanently delete all your mood entries. This action cannot be undone.")
        }
        .sheet(isPresented: $showingExportSheet) {
            ExportDataView(
                entries: dataManager.entries,
                isDark: isDarkMode,
                csvURLProvider: { dataManager.exportCSVURL() }
            )
        }
        .alert(L10n.string("Authentication Unavailable"), isPresented: $showingBiometricAlert) {
            Button(L10n.string("OK"), role: .cancel) { }
        } message: {
            Text(biometricAlertMessage)
        }
        .sheet(isPresented: $showingSpectrumCustomizer) {
            MoodSpectrumCustomizerSheet(isDark: isDarkMode)
        }
    }

    // MARK: - Notification Functions

    @ViewBuilder
    private func sectionHeader(title: LocalizedStringKey, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(tint.opacity(isDarkMode ? 0.22 : 0.16))
                )
            Text(title)
                .font(AppFont.subheadline(design: .rounded))
                .fontWeight(.semibold)
                .foregroundColor(theme.textPrimary)
        }
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                print("✅ Notification permission granted")
            } else if let error = error {
                print("❌ Notification permission error: \(error.localizedDescription)")
            } else {
                print("⚠️ Notification permission denied")
            }
        }
    }

    private func scheduleDailyNotification(at time: Date) {
        // Use NotificationManager to schedule with actionable buttons
        notificationManager.scheduleDailyReminder(at: time)
    }

    private func cancelDailyNotification() {
        // Use NotificationManager to cancel
        notificationManager.cancelDailyReminder()
    }

    private func insertMockData() {
        let calendar = Calendar.current
        let today = Date()
        let moods = MoodType.allCases
        let notes = [
            "Had a great day at work!",
            "Feeling tired but content",
            "Relaxing evening with friends",
            "Productive morning session",
            "Just finished a good workout",
            "Enjoying some quiet time",
            "Had an interesting conversation",
            "Feeling grateful today",
            "Just woke up feeling refreshed",
            "End of day reflection",
            ""
        ]

        // Generate entries for past 3 months (90 days)
        for dayOffset in 0..<90 {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }

            // Randomly generate 1-3 entries per day
            let entriesPerDay = Int.random(in: 1...3)

            for entryIndex in 0..<entriesPerDay {
                // Random time throughout the day
                let hour = (entryIndex == 0) ? Int.random(in: 8...11) :
                          (entryIndex == 1) ? Int.random(in: 12...17) :
                          Int.random(in: 18...22)

                var components = calendar.dateComponents([.year, .month, .day], from: date)
                components.hour = hour
                components.minute = Int.random(in: 0...59)

                guard let entryDate = calendar.date(from: components) else { continue }

                // Random mood and note
                let mood = moods.randomElement() ?? .neutral
                let note = notes.randomElement() ?? ""

                // Create entry
                let entry = MoodEntry(
                    id: UUID(),
                    date: entryDate,
                    mood: mood,
                    note: note,
                    photoData: nil,
                    audioData: nil,
                    audioDuration: nil
                )

                dataManager.entries.append(entry)
            }
        }

        // Sort entries by date (newest first)
        dataManager.entries.sort { $0.date > $1.date }

        // Save to UserDefaults
        if let data = try? JSONEncoder().encode(dataManager.entries) {
            UserDefaults.standard.set(data, forKey: "moodEntries")
        }

        print("✅ Inserted mock data: \(dataManager.entries.count) total entries")
    }

    private func resetOnboarding() {
        UserDefaults.standard.set(false, forKey: "hasCompletedOnboarding")
        print("✅ Onboarding reset - restart app to view onboarding pages")
    }
}

// MARK: - Export Data View
struct ExportDataView: View {
    let entries: [MoodEntry]
    let isDark: Bool
    var csvURLProvider: () -> URL? = { nil }
    @Environment(\.dismiss) var dismiss

    @State private var showingPDFReport = false

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        NavigationView {
            ZStack {
                (isDark ? Color.darkTheme.bgDarker : Color.lightTheme.bgLight)
                    .ignoresSafeArea()

                VStack(spacing: 20) {
                    Text("Export Your Data")
                        .font(AppFont.title2(design: .rounded))
                        .fontWeight(.bold)
                        .foregroundColor(theme.textPrimary)

                    Text("Choose how you'd like to export your mood history")
                        .font(AppFont.subheadline(design: .rounded))
                        .foregroundColor(theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    VStack(spacing: 15) {
                        Button(action: { showingPDFReport = true }) {
                            HStack {
                                Image(systemName: "doc.richtext")
                                    .font(.title2)
                                Text(L10n.string("Export as PDF Report"))
                                    .font(.system(.headline, design: .rounded))
                                Spacer()
                            }
                            .foregroundColor(theme.textPrimary)
                            .padding()
                            .background((isDark ? Color.white : Color.gray).opacity(0.1))
                            .cornerRadius(12)
                        }

                        Button(action: exportAsCSV) {
                            HStack {
                                Image(systemName: "tablecells")
                                    .font(.title2)
                                Text("Export as CSV")
                                    .font(.system(.headline, design: .rounded))
                                Spacer()
                            }
                            .foregroundColor(theme.textPrimary)
                            .padding()
                            .background((isDark ? Color.white : Color.gray).opacity(0.1))
                            .cornerRadius(12)
                        }

                        Button(action: exportAsText) {
                            HStack {
                                Image(systemName: "doc.text")
                                    .font(.title2)
                                Text("Export as Text")
                                    .font(.system(.headline, design: .rounded))
                                Spacer()
                            }
                            .foregroundColor(theme.textPrimary)
                            .padding()
                            .background((isDark ? Color.white : Color.gray).opacity(0.1))
                            .cornerRadius(12)
                        }
                    }
                    .padding(.horizontal, 25)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundColor(theme.textPrimary)
                }
            }
            .sheet(isPresented: $showingPDFReport) {
                MoodReportExportSheet(entries: entries, isDark: isDark)
            }
        }
    }

    private func exportAsText() {
        let text = entries.map { "\($0.formattedDate) \($0.formattedTime) - \($0.resolvedMood.displayName): \($0.note)" }
            .joined(separator: "\n")

        shareItems([text])
    }

    private func exportAsCSV() {
        if let url = csvURLProvider() {
            shareItems([url])
            return
        }
        var csv = "Date,Time,Mood,Note\n"
        csv += entries.map {
            "\(csvEscape($0.formattedDate)),\(csvEscape($0.formattedTime)),\(csvEscape($0.resolvedMood.displayName)),\(csvEscape($0.note))"
        }
        .joined(separator: "\n")

        shareItems([csv])
    }

    private func csvEscape(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    private func shareItems(_ items: [Any]) {
        let activityVC = UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
        )

        let windowScene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
            ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        let keyWindow = windowScene?.windows.first(where: \.isKeyWindow) ?? windowScene?.windows.first

        if let rootVC = keyWindow?.rootViewController {
            var topVC = rootVC
            while let presented = topVC.presentedViewController {
                topVC = presented
            }

            if let popoverController = activityVC.popoverPresentationController {
                popoverController.sourceView = topVC.view
                popoverController.sourceRect = CGRect(
                    x: topVC.view.bounds.midX,
                    y: topVC.view.bounds.midY,
                    width: 0,
                    height: 0
                )
                popoverController.permittedArrowDirections = []
            }

            topVC.present(activityVC, animated: true)
        }
    }
}

private struct InteractivePopGestureEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        PopGestureController()
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    private final class PopGestureController: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
            navigationController?.interactivePopGestureRecognizer?.delegate = nil
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(DataManager())
}
