//
//  GlowingButton.swift
//  DailyMoodTracker
//
//  Animated button with gradient and glow effect
//

import SwiftUI

struct GlowingButton: View {
    let title: String
    let action: () -> Void
    var isEnabled: Bool = true
    var colors: [Color] = [Color(hex: "394D43"), Color(hex: "394D43")]
    var textColor: Color = Color(hex: "FFFDF9")
    var disabledBackground: Color = Color(hex: "303934")
    var disabledTextColor: Color = Color(hex: "8A948D")

    @State private var isPressed = false

    var body: some View {
        Button(action: {
            if isEnabled {
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
                action()
            }
        }) {
            Text(title)
                .font(.system(size: 17, weight: .semibold, design: .default))
                .foregroundColor(isEnabled ? textColor : disabledTextColor)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(isEnabled ? (colors.first ?? Color(hex: "394D43")) : disabledBackground)
                        // Subtle crystal-glass specular sheen
                        RoundedRectangle(cornerRadius: 16)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(isEnabled ? 0.24 : 0.08), Color.clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.white.opacity(isEnabled ? 0.28 : 0.12), lineWidth: 1)
                    }
                )
                .shadow(color: isEnabled ? (colors.first ?? Color.clear).opacity(0.22) : Color.clear, radius: 8, x: 0, y: 3)
                .scaleEffect(isPressed ? 0.97 : 1.0)
        }
        .disabled(!isEnabled)
        .buttonStyle(PlainButtonStyle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    withAnimation(.easeInOut(duration: 0.1)) {
                        isPressed = true
                    }
                }
                .onEnded { _ in
                    withAnimation(.easeInOut(duration: 0.1)) {
                        isPressed = false
                    }
                }
        )
    }
}

// MARK: - Mood Button Component (Enhanced)
struct EnhancedMoodButton: View {
    let mood: MoodType
    let isSelected: Bool
    let action: () -> Void

    @State private var isPulsing = false

    var body: some View {
        Button(action: {
            // Haptic feedback
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            action()
        }) {
            GeometryReader { geometry in
                VStack(spacing: 6) {
                    MoodEmojiView(emoji: mood.emoji, size: min(geometry.size.width * 0.8, 60))
                        .scaleEffect(isSelected ? 1.15 : 1.0)
                        .shadow(
                            color: isSelected ? mood.color.opacity(0.5) : .clear,
                            radius: isPulsing && isSelected ? 15 : 5,
                            x: 0,
                            y: 0
                        )
                        .frame(maxWidth: .infinity)

                    Text(mood.name)
                        .font(.system(.caption2, design: .rounded))
                        .fontWeight(isSelected ? .semibold : .regular)
                        .foregroundColor(isSelected ? mood.color : .primary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .aspectRatio(0.85, contentMode: .fit)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
        .onChange(of: isSelected) { newValue in
            if newValue {
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                    isPulsing = true
                }
            } else {
                isPulsing = false
            }
        }
    }
}

// MARK: - Centralized Emoji Presentation Architecture (Native vs. Clay)
enum MoodEmojiStyle: Equatable {
    case native
    case clay
}

enum ClayEmojiAssetResolver {
    static let assetMap: [String: String] = [
        "😊": "mood_happy",
        "😐": "mood_neutral",
        "😴": "mood_sleepy",
        "😡": "mood_angry",
        "🥳": "mood_party",
        "🤯": "mood_mindblown",
        "😔": "mood_sad",
        "🥰": "mood_loved",
        "😎": "mood_cool",
        "😢": "mood_crying",
        "🤩": "mood_starstruck",
        "😌": "mood_relieved",
        "😰": "mood_anxious",
        "🤗": "mood_hug",
        "🤔": "mood_thinking",
        "😇": "mood_blessed",
        "🥹": "mood_touched",
        "😤": "mood_frustrated",
        "😮‍💨": "mood_breathe_out",
        "🌬️": "mood_breathe_in"
    ]

    /// Normalizes Unicode variation selector-16 (\u{FE0F}) for reliable lookup without altering stored emoji identity
    static func assetName(for emoji: String) -> String? {
        if let exact = assetMap[emoji] {
            return exact
        }
        let stripped = emoji.replacingOccurrences(of: "\u{FE0F}", with: "")
        if let match = assetMap.first(where: { $0.key.replacingOccurrences(of: "\u{FE0F}", with: "") == stripped }) {
            return match.value
        }
        return nil
    }
}

/// Centralized Emoji View supporting `.native` (interactive Home) and `.clay` (secondary & analytics screens)
struct MoodEmojiView: View {
    let emoji: String
    var style: MoodEmojiStyle = .clay
    var size: CGFloat = 44

    var body: some View {
        if style == .clay, let assetName = ClayEmojiAssetResolver.assetName(for: emoji) {
            Image(assetName)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityLabel(emoji)
        } else {
            Text(emoji)
                .font(.system(size: size * 0.88))
                .frame(width: size, height: size)
                .accessibilityLabel(emoji)
        }
    }
}

#Preview {
    VStack(spacing: 30) {
        GlowingButton(title: "Save Mood", action: {
            print("Button tapped")
        }, isEnabled: true)
        .padding()

        GlowingButton(title: "Disabled", action: {}, isEnabled: false)
        .padding()

        HStack(spacing: 20) {
            EnhancedMoodButton(mood: .happy, isSelected: true) {
                print("Happy selected")
            }

            EnhancedMoodButton(mood: .sad, isSelected: false) {
                print("Sad selected")
            }
        }
        .padding()
    }
    .background(GradientBackground(timeOfDay: .morning))
}
