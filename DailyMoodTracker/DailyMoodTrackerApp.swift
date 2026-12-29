//
//  DailyMoodTrackerApp.swift
//  DailyMoodTracker
//
//  Main app entry point with tab navigation and onboarding
//

import SwiftUI
import UserNotifications
import LocalAuthentication

@main
struct DailyMoodTrackerApp: App {
    @StateObject private var dataManager = DataManager()
    @StateObject private var notificationManager = NotificationManager.shared
    @State private var hasCompletedOnboarding = CommandLine.arguments.contains("-resetOnboarding")
        ? false
        : UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
    @AppStorage("biometricLockEnabled") private var biometricLockEnabled: Bool = false
    @AppStorage(AppLanguage.storageKey) private var appLanguage: String = AppLanguage.defaultCode
    @State private var isUnlocked = false
    @State private var authErrorMessage: String? = nil
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if CommandLine.arguments.contains("-resetCustomEmojis") {
            UserDefaults.standard.removeObject(forKey: "savedCustomEmojis")
        }
        let manager = DataManager()
        _dataManager = StateObject(wrappedValue: manager)
        NotificationManager.shared.setDataManager(manager)
        WatchConnectivityManager.shared.activate(dataManager: manager)
        // Set up notification delegate immediately on launch (including background wakes)
        setupNotificationDelegate()
        AppFont.applyGlobalUIKitAppearance()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if hasCompletedOnboarding {
                    ZStack {
                        MainTabView()
                            .environmentObject(dataManager)
                            .environmentObject(notificationManager)
                            .onAppear {
                                // CRITICAL: Connect the SAME DataManager instance to NotificationManager
                                // This ensures moods logged from notifications appear in the app
                                notificationManager.setDataManager(dataManager)

                                // Clear badge when app opens
                                clearNotificationBadge()

                                if biometricLockEnabled && !isUnlocked {
                                    authenticate()
                                } else {
                                    isUnlocked = true
                                }

                                print("✅ NotificationManager connected to DataManager")
                            }

                        if notificationManager.shouldOpenWeeklyStory && (!biometricLockEnabled || isUnlocked) {
                            WeeklyStoryView(
                                entries: dataManager.entries,
                                isDark: UserDefaults.standard.object(forKey: "darkModeEnabled") as? Bool ?? true,
                                onDismiss: { notificationManager.shouldOpenWeeklyStory = false },
                                onStartBreathing: { _ in notificationManager.shouldOpenWeeklyStory = false }
                            )
                        }

                        if biometricLockEnabled && !isUnlocked {
                            BiometricLockView(
                                biometry: BiometricAuthManager.shared.currentBiometryKind(),
                                errorMessage: authErrorMessage,
                                onUnlock: authenticate
                            )
                            .zIndex(100)
                            .transition(.opacity)
                        }
                    }
                } else {
                    OnboardingView(hasCompletedOnboarding: $hasCompletedOnboarding)
                        .onAppear {
                            // Also connect DataManager during onboarding
                            notificationManager.setDataManager(dataManager)
                        }
                }
            }
            .environment(\.font, AppFont.body())
            .environment(\.locale, Locale(identifier: appLanguage))
            .environment(\.layoutDirection, appLanguage == AppLanguage.fa.rawValue ? .rightToLeft : .leftToRight)
            .id(appLanguage)
            .onChange(of: appLanguage) { _ in
                AppFont.applyGlobalUIKitAppearance()
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                // Reload entries so any background/Watch notification saves appear immediately
                dataManager.loadEntries()
                dataManager.syncWithCloud()
                NotificationManager.shared.updateRecentCustomEmojis(from: dataManager.entries)
                // Clear badge when app becomes active (opened from notification or foreground)
                clearNotificationBadge()
                if biometricLockEnabled && !isUnlocked {
                    authenticate()
                }
            } else if newPhase == .background && biometricLockEnabled {
                isUnlocked = false
            }
        }
    }

    /// Set up notification center delegate
    private func setupNotificationDelegate() {
        // Set NotificationManager as the delegate for handling notification actions
        UNUserNotificationCenter.current().delegate = NotificationManager.shared
        print("✅ Notification delegate configured")
    }

    private func authenticate() {
        authErrorMessage = nil
        BiometricAuthManager.shared.authenticate(reason: L10n.string("Unlock your MoodFlex journal")) { result in
            switch result {
            case .success:
                withAnimation {
                    isUnlocked = true
                    authErrorMessage = nil
                }
            case .failure(let error):
                let laError = error as? LAError
                if laError?.code != .userCancel && laError?.code != .systemCancel && laError?.code != .appCancel {
                    authErrorMessage = error.localizedDescription
                }
            }
        }
    }

    private func clearNotificationBadge() {
        UNUserNotificationCenter.current().setBadgeCount(0) { error in
            if let error = error {
                print("❌ Error clearing badge: \(error.localizedDescription)")
            } else {
                print("✅ Notification badge cleared")
            }
        }
    }
}

// MARK: - Main Tab View
struct MainTabView: View {
    @AppStorage("darkModeEnabled") private var isDarkMode: Bool = true
    @ObservedObject private var themeManager = MoodThemeManager.shared
    @State private var selectedTab: Int = CommandLine.arguments.contains("-openInsights") ? 2 : 0

    init() {
        let dark = UserDefaults.standard.object(forKey: "darkModeEnabled") as? Bool ?? true
        configureTabBar(isDark: dark, accent: dark ? Color.darkTheme.accent : Color.lightTheme.accent)
    }

    private func configureTabBar(isDark: Bool, accent: Color) {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(MoodThemeManager.shared.activeBackgroundColor(isDark: isDark))

        let normalColor = UIColor(isDark ? Color(hex: "A9B2AB") : Color(hex: "686C68"))
        let selectedColor = UIColor(accent)

        let tabFont = AppFont.tabBarUIFont()
        appearance.stackedLayoutAppearance.normal.iconColor = normalColor
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [
            .foregroundColor: normalColor,
            .font: tabFont
        ]

        appearance.stackedLayoutAppearance.selected.iconColor = selectedColor
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [
            .foregroundColor: selectedColor,
            .font: tabFont
        ]

        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance

        // Update already-mounted UITabBar instances immediately on Light <-> Dark toggle
        DispatchQueue.main.async {
            for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                for window in scene.windows {
                    Self.updateTabBars(in: window.rootViewController, appearance: appearance, tint: selectedColor)
                }
            }
        }
    }

    private static func updateTabBars(in vc: UIViewController?, appearance: UITabBarAppearance, tint: UIColor) {
        guard let vc else { return }
        if let tabVC = vc as? UITabBarController {
            tabVC.tabBar.standardAppearance = appearance
            tabVC.tabBar.scrollEdgeAppearance = appearance
            tabVC.tabBar.tintColor = tint
        }
        for child in vc.children {
            updateTabBars(in: child, appearance: appearance, tint: tint)
        }
        if let presented = vc.presentedViewController {
            updateTabBars(in: presented, appearance: appearance, tint: tint)
        }
    }

    var body: some View {
        let activeAccent = themeManager.activeAccent(isDark: isDarkMode)
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)

            HistoryView()
                .tabItem {
                    Label("History", systemImage: "calendar")
                }
                .tag(1)

            InsightsView()
                .tabItem {
                    Label("Insights", systemImage: "chart.bar.fill")
                }
                .tag(2)
        }
        .tint(activeAccent)
        .preferredColorScheme(isDarkMode ? .dark : .light)
        .onChange(of: isDarkMode) { newValue in
            configureTabBar(isDark: newValue, accent: themeManager.activeAccent(isDark: newValue))
        }
        .onChange(of: themeManager.selectedMoodId) { _ in
            configureTabBar(isDark: isDarkMode, accent: themeManager.activeAccent(isDark: isDarkMode))
        }
    }
}

// MARK: - Biometric Lock Overlay
struct BiometricLockView: View {
    let biometry: BiometricAuthManager.BiometryKind
    let errorMessage: String?
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            Color.darkTheme.bgDarker.ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 56))
                    .foregroundColor(Color.darkTheme.accent)
                Text(L10n.string("MoodFlex is Locked"))
                    .font(AppFont.title2(design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(Color.darkTheme.textPrimary)

                if let errorMessage, !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(AppFont.caption(design: .rounded))
                        .foregroundColor(Color.darkTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                Button(action: onUnlock) {
                    Label(biometry.unlockButtonTitle, systemImage: biometry.systemImage)
                        .font(AppFont.body(design: .rounded))
                        .fontWeight(.semibold)
                        .foregroundColor(Color.darkTheme.accent.accessibleForeground)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Color.darkTheme.accent))
                }
            }
        }
    }
}

#Preview {
    MainTabView()
        .environmentObject(DataManager())
}
