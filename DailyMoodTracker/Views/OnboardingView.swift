//
//  OnboardingView.swift
//  DailyMoodTracker
//
//  Three-slide Scandinavian Quiet Luxury onboarding flow
//

import SwiftUI
import Combine

struct OnboardingView: View {
    @Binding var hasCompletedOnboarding: Bool
    @AppStorage("darkModeEnabled") private var isDarkMode: Bool = true
    @State private var currentPage = 0
    @State private var moodCycleIndex = 0

    private let onboardingMoods: [SpectrumMood] = [.happy, .neutral, .sad, .angry, .tired]
    private let cycleTimer = Timer.publish(every: 2.2, on: .main, in: .common).autoconnect()

    private var activeMood: SpectrumMood {
        onboardingMoods[moodCycleIndex % onboardingMoods.count]
    }

    private var theme: ThemeColors {
        isDarkMode ? Color.darkTheme : Color.lightTheme
    }

    private var pageBackgroundColor: Color {
        if currentPage == 0 {
            return Color(hex: isDarkMode ? activeMood.darkBgHex : activeMood.lightBgHex)
        }
        return isDarkMode ? Color(hex: "191E1C") : Color(hex: "F7F5F0")
    }

    private var pageAccentColor: Color {
        if currentPage == 0 {
            return Color(hex: activeMood.defaultHex)
        } else if currentPage == 1 {
            return Color(hex: "8EAD9C") // Eucalyptus
        } else {
            return Color(hex: "D9B66F") // Saffron Gold
        }
    }

    var body: some View {
        ZStack {
            pageBackgroundColor
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.65), value: moodCycleIndex)
                .animation(.easeInOut(duration: 0.55), value: currentPage)

            RadialGradient(
                colors: [
                    pageAccentColor.opacity(isDarkMode ? 0.22 : 0.18),
                    Color.clear
                ],
                center: .top,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.65), value: moodCycleIndex)
            .animation(.easeInOut(duration: 0.55), value: currentPage)

            FinePaperGrainView(isDark: isDarkMode)

            VStack(spacing: 0) {
                // Skip button
                if currentPage < 2 {
                    HStack {
                        Spacer()
                        Button(action: completeOnboarding) {
                            Text("Skip")
                                .font(.system(.subheadline, design: .default))
                                .fontWeight(.medium)
                                .foregroundColor(theme.textSecondary)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 9)
                        }
                    }
                    .padding(.top, 16)
                    .padding(.horizontal, 16)
                } else {
                    Spacer()
                        .frame(height: 56)
                }

                TabView(selection: $currentPage) {
                    // Slide 1: Cycling 5-Mood Zoom & Dynamic Theme
                    OnboardingSlide1(
                        moods: onboardingMoods,
                        activeIndex: moodCycleIndex,
                        isDark: isDarkMode
                    )
                    .tag(0)

                    // Slide 2: Build Awareness
                    OnboardingSlide2(isDark: isDarkMode)
                        .tag(1)

                    // Slide 3: Discover Patterns
                    OnboardingSlide3(isDark: isDarkMode)
                        .tag(2)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .always))

                // Bottom CTA
                HStack(spacing: 16) {
                    if currentPage < 2 {
                        Button(action: nextPage) {
                            Text("Next")
                                .font(.system(size: 17, weight: .semibold, design: .default))
                                .foregroundColor(theme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 16)
                                            .fill(.ultraThinMaterial)
                                        RoundedRectangle(cornerRadius: 16)
                                            .fill((isDarkMode ? Color(hex: "303934") : Color(hex: "FFFDF9")).opacity(0.65))
                                        RoundedRectangle(cornerRadius: 16)
                                            .fill(LinearGradient(colors: [Color.white.opacity(isDarkMode ? 0.16 : 0.45), Color.clear], startPoint: .top, endPoint: .center))
                                        RoundedRectangle(cornerRadius: 16)
                                            .stroke(Color.white.opacity(isDarkMode ? 0.18 : 0.62), lineWidth: 1)
                                    }
                                )
                        }
                        .buttonStyle(.plain)
                    } else {
                        let ctaColor = Color(hex: "8EAD9C")
                        GlowingButton(
                            title: "Get Started",
                            action: completeOnboarding,
                            isEnabled: true,
                            colors: [ctaColor, ctaColor],
                            textColor: ctaColor.accessibleForeground
                        )
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 36)
            }
        }
        .onReceive(cycleTimer) { _ in
            guard currentPage == 0 else { return }
            withAnimation(.easeInOut(duration: 0.65)) {
                moodCycleIndex = (moodCycleIndex + 1) % onboardingMoods.count
            }
        }
        .animation(.easeInOut(duration: 0.45), value: currentPage)
    }

    private func nextPage() {
        withAnimation(.easeInOut(duration: 0.4)) {
            currentPage += 1
        }
    }

    private func completeOnboarding() {
        hasCompletedOnboarding = true
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
    }
}

// MARK: - Slide 1: 5-Mood Zoom & Dynamic Theme Showcase
struct OnboardingSlide1: View {
    let moods: [SpectrumMood]
    let activeIndex: Int
    let isDark: Bool

    @State private var zoomPulse = false

    private var activeMood: SpectrumMood {
        moods[activeIndex % moods.count]
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            // Central Morphing Ceramic Shape with Zooming Emoji
            AnimatedMoodObjectView(
                shapeType: activeMood.shapeType,
                color: Color(hex: activeMood.defaultHex),
                emoji: activeMood.emoji,
                moodName: activeMood.name,
                isDark: isDark,
                size: 148
            )
            .scaleEffect(zoomPulse ? 1.07 : 0.96)
            .animation(.spring(response: 0.55, dampingFraction: 0.72), value: zoomPulse)
            .onChange(of: activeIndex) { _ in
                zoomPulse = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    zoomPulse = false
                }
            }

            // 5-Emoji Indicator Strip showing progression
            HStack(spacing: 14) {
                ForEach(Array(moods.enumerated()), id: \.element.id) { idx, mood in
                    let isActive = idx == (activeIndex % moods.count)
                    Text(mood.emoji)
                        .font(.system(size: isActive ? 32 : 24))
                        .scaleEffect(isActive ? 1.15 : 0.9)
                        .opacity(isActive ? 1.0 : 0.45)
                        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: activeIndex)
                }
            }
            .padding(.top, 4)

            VStack(spacing: 14) {
                Text("Welcome to\nMoodFlex")
                    .font(.system(size: 32, weight: .medium, design: .serif))
                    .foregroundColor(theme.textPrimary)
                    .multilineTextAlignment(.center)

                Text("Each feeling shapes your space — calmly track your emotions and see your mood reflected in real time.")
                    .font(.system(.body, design: .default))
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 34)
                    .lineSpacing(5)
            }

            Spacer()
        }
    }
}

// MARK: - Slide 2: Build Awareness
struct OnboardingSlide2: View {
    let isDark: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(spacing: 34) {
            Spacer()

            ZStack {
                MorphingMoodShape(vector: MoodShapeDefinition.vector(for: .calmOval))
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: "8EAD9C").opacity(isDark ? 0.34 : 0.28),
                                Color(hex: "8EAD9C").opacity(isDark ? 0.16 : 0.12)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        MorphingMoodShape(vector: MoodShapeDefinition.vector(for: .calmOval))
                            .stroke(Color.white.opacity(isDark ? 0.16 : 0.55), lineWidth: 1)
                    )
                    .frame(width: 170, height: 170)

                Image(systemName: "calendar")
                    .font(.system(size: 68, weight: .light))
                    .foregroundColor(Color(hex: "8EAD9C"))
            }

            VStack(spacing: 14) {
                Text("Build Your\nEmotional Awareness")
                    .font(.system(size: 30, weight: .medium, design: .serif))
                    .foregroundColor(theme.textPrimary)
                    .multilineTextAlignment(.center)

                Text("Log your moods daily to see your emotional journey unfold and build a deeper connection with yourself.")
                    .font(.system(.body, design: .default))
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 34)
                    .lineSpacing(5)
            }

            Spacer()
        }
    }
}

// MARK: - Slide 3: Discover Patterns
struct OnboardingSlide3: View {
    let isDark: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(spacing: 34) {
            Spacer()

            ZStack {
                MorphingMoodShape(vector: MoodShapeDefinition.vector(for: .amazingBlossom))
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: "D9B66F").opacity(isDark ? 0.34 : 0.28),
                                Color(hex: "D9B66F").opacity(isDark ? 0.16 : 0.12)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        MorphingMoodShape(vector: MoodShapeDefinition.vector(for: .amazingBlossom))
                            .stroke(Color.white.opacity(isDark ? 0.16 : 0.55), lineWidth: 1)
                    )
                    .frame(width: 170, height: 170)

                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 66, weight: .light))
                    .foregroundColor(Color(hex: "D9B66F"))
            }

            VStack(spacing: 14) {
                Text("Discover Your\nPatterns")
                    .font(.system(size: 30, weight: .medium, design: .serif))
                    .foregroundColor(theme.textPrimary)
                    .multilineTextAlignment(.center)

                Text("Gain gentle insights into your mental well-being and identify triggers to build healthier daily rhythms.")
                    .font(.system(.body, design: .default))
                    .foregroundColor(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 34)
                    .lineSpacing(5)
            }

            Spacer()
        }
    }
}

#Preview {
    OnboardingView(hasCompletedOnboarding: .constant(false))
}
