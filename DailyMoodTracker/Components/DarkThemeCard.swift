//
//  DarkThemeCard.swift
//  DailyMoodTracker
//
//  Scandinavian Quiet Luxury Theme System, Vector Morphing Ceramic Shapes & Editorial Components
//

import SwiftUI
import AudioToolbox
import AVFoundation
import CoreHaptics

// MARK: - Accessible Contrast Helper
extension Color {
    /// Returns Soft Ink (#292D2B) or Ivory (#FFFDF9) for optimal WCAG contrast on this background color
    var accessibleForeground: Color {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return lum > 0.56 ? Color(hex: "292D2B") : Color(hex: "FFFDF9")
    }
}

// MARK: - Matte Editorial Surface Card
struct DarkThemeCard<Content: View>: View {
    let padding: CGFloat
    let content: Content
    let isDark: Bool
    let cornerRadius: CGFloat
    let glowColor: Color?

    init(padding: CGFloat = 20, isDark: Bool = true, cornerRadius: CGFloat = 16, glowColor: Color? = nil, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.isDark = isDark
        self.cornerRadius = cornerRadius
        self.glowColor = glowColor
        self.content = content()
    }

    var body: some View {
        let surfaceColor = isDark ? Color(hex: "2D3631") : Color(hex: "FFFDF9")
        let defaultBorder = isDark ? Color(hex: "404B45") : Color(hex: "E3DFD7")
        let borderColor = glowColor?.opacity(isDark ? 0.35 : 0.40) ?? defaultBorder

        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(surfaceColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .stroke(borderColor, lineWidth: 1)
                    )
                    .shadow(
                        color: Color.black.opacity(isDark ? 0.18 : 0.04),
                        radius: 10,
                        x: 0,
                        y: 3
                    )
            )
    }
}

/// Subtle fine paper grain texture
struct FinePaperGrainView: View {
    let isDark: Bool

    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 1337
            let count = 800
            let dotColor = (isDark ? Color.white : Color(hex: "292D2B")).opacity(isDark ? 0.022 : 0.024)
            for _ in 0..<count {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = CGFloat((seed >> 32) % UInt64(max(1, Int(size.width))))
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let y = CGFloat((seed >> 32) % UInt64(max(1, Int(size.height))))
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.0, height: 1.0)), with: .color(dotColor))
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

/// Theme-aware matte background that dynamically reflects the active mood
struct DarkThemeBackground: View {
    let isDark: Bool
    @ObservedObject private var themeManager = MoodThemeManager.shared

    init(isDark: Bool = true) {
        self.isDark = isDark
    }

    var body: some View {
        let baseBg = themeManager.activeBackgroundColor(isDark: isDark)
        let accentTint = themeManager.activeAccent(isDark: isDark)
        ZStack {
            baseBg
                .ignoresSafeArea()
            RadialGradient(
                colors: [
                    accentTint.opacity(isDark ? 0.14 : 0.10),
                    Color.clear
                ],
                center: .top,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()
            FinePaperGrainView(isDark: isDark)
        }
        .animation(.easeInOut(duration: 0.55), value: themeManager.selectedMoodId)
    }
}

/// Secondary surface card (Oat Milk / Charcoal Sage)
struct DarkThemeNestedCard<Content: View>: View {
    let padding: CGFloat
    let content: Content
    let isDark: Bool

    init(padding: CGFloat = 16, isDark: Bool = true, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.isDark = isDark
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isDark ? Color(hex: "303934") : Color(hex: "EDE9E1"))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7"), lineWidth: 1)
                    )
            )
    }
}

// MARK: - Mood Shape Types & Vector Arithmetic Morphing
enum MoodShapeType: String, Codable, CaseIterable, Identifiable {
    case idleCircle = "idle_circle"
    case amazingBlossom = "amazing_blossom"
    case happyCloud = "happy_cloud"
    case calmOval = "calm_oval"
    case neutralCircle = "neutral_circle"
    case sadTeardrop = "sad_teardrop"
    case anxiousWavy = "anxious_wavy"
    case angryFlame = "angry_flame"
    case tiredPebble = "tired_pebble"
    case lovedHeart = "loved_heart"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .idleCircle: return "Soft Circle"
        case .amazingBlossom: return "Blossom"
        case .happyCloud: return "Cloud"
        case .calmOval: return "Calm Pebble"
        case .neutralCircle: return "Balanced"
        case .sadTeardrop: return "Teardrop"
        case .anxiousWavy: return "Wavy"
        case .angryFlame: return "Flame"
        case .tiredPebble: return "Resting Stone"
        case .lovedHeart: return "Soft Heart"
        }
    }

    /// 8 selectable presets for Custom Mood Editor
    static var selectablePresets: [MoodShapeType] {
        [.amazingBlossom, .happyCloud, .calmOval, .neutralCircle, .sadTeardrop, .anxiousWavy, .angryFlame, .tiredPebble, .lovedHeart]
    }
}

/// 32-point normalized polar vector + aspect factors for smooth VectorArithmetic shape morphing
struct PolarVector32: VectorArithmetic, Equatable {
    var radii: [Double] // Always 32 values
    var scaleX: Double
    var scaleY: Double
    var yBias: Double

    static let pointCount = 32

    static var zero: PolarVector32 {
        PolarVector32(radii: Array(repeating: 0, count: pointCount), scaleX: 0, scaleY: 0, yBias: 0)
    }

    static func + (lhs: PolarVector32, rhs: PolarVector32) -> PolarVector32 {
        PolarVector32(
            radii: zip(lhs.radii, rhs.radii).map(+),
            scaleX: lhs.scaleX + rhs.scaleX,
            scaleY: lhs.scaleY + rhs.scaleY,
            yBias: lhs.yBias + rhs.yBias
        )
    }

    static func - (lhs: PolarVector32, rhs: PolarVector32) -> PolarVector32 {
        PolarVector32(
            radii: zip(lhs.radii, rhs.radii).map(-),
            scaleX: lhs.scaleX - rhs.scaleX,
            scaleY: lhs.scaleY - rhs.scaleY,
            yBias: lhs.yBias - rhs.yBias
        )
    }

    mutating func scale(by rhs: Double) {
        for i in 0..<radii.count {
            radii[i] *= rhs
        }
        scaleX *= rhs
        scaleY *= rhs
        yBias *= rhs
    }

    var magnitudeSquared: Double {
        let rSum = radii.reduce(0) { $0 + $1 * $1 }
        return rSum + scaleX * scaleX + scaleY * scaleY + yBias * yBias
    }
}

enum MoodShapeDefinition {
    static func vector(for type: MoodShapeType, phase: Double = 0) -> PolarVector32 {
        let n = PolarVector32.pointCount
        var radii = [Double](repeating: 1.0, count: n)

        switch type {
        case .idleCircle:
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                radii[i] = 0.88 + 0.025 * sin(2 * a + 0.4) + 0.015 * cos(3 * a)
            }
            return PolarVector32(radii: radii, scaleX: 0.96, scaleY: 0.96, yBias: 0)

        case .amazingBlossom:
            // 7-8 softly rounded asymmetric petals
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                radii[i] = 0.84 + 0.14 * cos(7 * a + 0.2) + 0.03 * sin(2 * a)
            }
            return PolarVector32(radii: radii, scaleX: 1.0, scaleY: 1.0, yBias: 0)

        case .happyCloud:
            // Plump, rounded cloud-like silhouette with soft asymmetry
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                radii[i] = 0.89 + 0.07 * sin(4 * a + 0.5) + 0.04 * cos(3 * a)
            }
            return PolarVector32(radii: radii, scaleX: 1.02, scaleY: 0.95, yBias: -0.02)

        case .calmOval:
            // Smooth horizontal oval pebble
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                radii[i] = 0.90 + 0.015 * sin(2 * a)
            }
            return PolarVector32(radii: radii, scaleX: 1.08, scaleY: 0.80, yBias: 0)

        case .neutralCircle:
            // Nearly perfect balanced circle
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                radii[i] = 0.90 + 0.008 * sin(3 * a)
            }
            return PolarVector32(radii: radii, scaleX: 0.96, scaleY: 0.96, yBias: 0)

        case .sadTeardrop:
            // Soft water-drop: tapered top (-pi/2), rounded lower belly (+pi/2)
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                let sinA = sin(a) // -1 at top, +1 at bottom
                let topTaper = sinA < 0 ? 0.24 * abs(sinA) : 0.0
                let bottomFullness = sinA > 0 ? 0.08 * sinA : 0.0
                radii[i] = 0.86 - topTaper + bottomFullness
            }
            return PolarVector32(radii: radii, scaleX: 0.88, scaleY: 1.04, yBias: 0.04)

        case .anxiousWavy:
            // Irregular wavy organic blob with subtle continuous contour phase
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                radii[i] = 0.85 + 0.085 * sin(5 * a + phase) + 0.045 * cos(3 * a - phase * 0.7)
            }
            return PolarVector32(radii: radii, scaleX: 0.98, scaleY: 0.96, yBias: 0)

        case .angryFlame:
            // Flame-inspired organic silhouette with rounded angular contours (no sharp spikes)
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                let upwardReach = sin(a) < -0.3 ? 0.08 * abs(sin(a)) : 0.0
                radii[i] = 0.84 + 0.10 * cos(5 * a + .pi / 2) + upwardReach
            }
            return PolarVector32(radii: radii, scaleX: 0.95, scaleY: 1.03, yBias: -0.02)

        case .tiredPebble:
            // Flattened, wide drooping stone
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                let droop = sin(a) > 0 ? 0.05 * sin(a) : -0.04 * abs(sin(a))
                radii[i] = 0.88 + droop
            }
            return PolarVector32(radii: radii, scaleX: 1.12, scaleY: 0.72, yBias: 0.05)

        case .lovedHeart:
            // Soft organic heart silhouette
            for i in 0..<n {
                let a = Double(i) / Double(n) * .pi * 2.0
                let topDip = sin(a) < -0.6 ? -0.18 * (abs(sin(a)) - 0.6) : 0.0
                let bottomPoint = sin(a) > 0.5 ? 0.10 * (sin(a) - 0.5) : 0.0
                radii[i] = 0.88 + 0.06 * cos(2 * a) + topDip + bottomPoint
            }
            return PolarVector32(radii: radii, scaleX: 0.98, scaleY: 0.94, yBias: 0.02)
        }
    }
}

/// True vector-interpolated SwiftUI Shape using Catmull-Rom -> Cubic Bézier splines
struct MorphingMoodShape: Shape {
    var vector: PolarVector32

    var animatableData: PolarVector32 {
        get { vector }
        set { vector = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let count = PolarVector32.pointCount
        guard vector.radii.count == count else { return Path(ellipseIn: rect) }

        let cx = rect.midX
        let cy = rect.midY + rect.height * vector.yBias
        let rx = (rect.width / 2.0) * vector.scaleX
        let ry = (rect.height / 2.0) * vector.scaleY

        var points: [CGPoint] = []
        points.reserveCapacity(count)
        for i in 0..<count {
            let angle = (Double(i) / Double(count)) * .pi * 2.0
            let r = max(0.25, vector.radii[i])
            points.append(CGPoint(
                x: cx + CGFloat(cos(angle) * r) * rx,
                y: cy + CGFloat(sin(angle) * r) * ry
            ))
        }

        // Closed Catmull-Rom spline converted to smooth Cubic Bézier curves
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)

        let tension: CGFloat = 6.0
        for i in 0..<count {
            let p0 = points[(i - 1 + count) % count]
            let p1 = points[i]
            let p2 = points[(i + 1) % count]
            let p3 = points[(i + 2) % count]

            let cp1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / tension,
                y: p1.y + (p2.y - p0.y) / tension
            )
            let cp2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / tension,
                y: p2.y - (p3.y - p1.y) / tension
            )
            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Mood Animation Configuration
struct MoodAnimationConfiguration {
    let breathDuration: Double
    let scaleMin: CGFloat
    let scaleMax: CGFloat
    let verticalDrift: CGFloat
    let morphDuration: Double

    static func config(for shape: MoodShapeType) -> MoodAnimationConfiguration {
        switch shape {
        case .idleCircle:
            return MoodAnimationConfiguration(breathDuration: 4.5, scaleMin: 0.98, scaleMax: 1.02, verticalDrift: 0, morphDuration: 0.65)
        case .amazingBlossom:
            return MoodAnimationConfiguration(breathDuration: 3.2, scaleMin: 0.95, scaleMax: 1.07, verticalDrift: -2, morphDuration: 0.72)
        case .happyCloud:
            return MoodAnimationConfiguration(breathDuration: 2.8, scaleMin: 0.97, scaleMax: 1.04, verticalDrift: 5, morphDuration: 0.65)
        case .calmOval:
            return MoodAnimationConfiguration(breathDuration: 5.8, scaleMin: 0.96, scaleMax: 1.04, verticalDrift: 0, morphDuration: 0.75)
        case .neutralCircle:
            return MoodAnimationConfiguration(breathDuration: 7.0, scaleMin: 0.99, scaleMax: 1.01, verticalDrift: 0, morphDuration: 0.60)
        case .sadTeardrop:
            return MoodAnimationConfiguration(breathDuration: 4.4, scaleMin: 0.98, scaleMax: 1.02, verticalDrift: 6, morphDuration: 0.72)
        case .anxiousWavy:
            return MoodAnimationConfiguration(breathDuration: 2.4, scaleMin: 0.97, scaleMax: 1.03, verticalDrift: 2, morphDuration: 0.62)
        case .angryFlame:
            return MoodAnimationConfiguration(breathDuration: 1.9, scaleMin: 0.94, scaleMax: 1.02, verticalDrift: -3, morphDuration: 0.60)
        case .tiredPebble:
            return MoodAnimationConfiguration(breathDuration: 6.2, scaleMin: 0.98, scaleMax: 1.02, verticalDrift: 3, morphDuration: 0.75)
        case .lovedHeart:
            return MoodAnimationConfiguration(breathDuration: 3.0, scaleMin: 0.96, scaleMax: 1.05, verticalDrift: -2, morphDuration: 0.68)
        }
    }
}

// MARK: - Centralized Mood Color Palette & Theme System
enum SpectrumMood: String, CaseIterable, Identifiable {
    case amazing = "amazing"
    case happy = "happy"
    case calm = "calm"
    case neutral = "neutral"
    case sad = "sad"
    case anxious = "anxious"
    case angry = "angry"
    case tired = "tired"

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .amazing: return "🤩"
        case .happy: return "😊"
        case .calm: return "😌"
        case .neutral: return "😐"
        case .sad: return "😔"
        case .anxious: return "😰"
        case .angry: return "😡"
        case .tired: return "😴"
        }
    }

    var name: String {
        switch self {
        case .amazing: return "Amazing"
        case .happy: return "Happy"
        case .calm: return "Calm"
        case .neutral: return "Neutral"
        case .sad: return "Sad"
        case .anxious: return "Anxious"
        case .angry: return "Angry"
        case .tired: return "Tired"
        }
    }

    var shapeType: MoodShapeType {
        switch self {
        case .amazing: return .amazingBlossom
        case .happy: return .happyCloud
        case .calm: return .calmOval
        case .neutral: return .neutralCircle
        case .sad: return .sadTeardrop
        case .anxious: return .anxiousWavy
        case .angry: return .angryFlame
        case .tired: return .tiredPebble
        }
    }

    // Rich, distinct, refined Mood Color Identities
    var defaultHex: String {
        switch self {
        case .amazing: return "F2C14E" // Rich Warm Gold
        case .happy: return "F08A65"   // Warm Tangerine Peach
        case .calm: return "5EB892"    // Fresh Sage Emerald
        case .neutral: return "9D8CD6" // Soft Periwinkle
        case .sad: return "5C92D1"     // Clear Ocean Blue
        case .anxious: return "9B6FC7" // Rich Plum Violet
        case .angry: return "D9383A"   // Pomegranate Red
        case .tired: return "7E93A6"   // Cool Slate Blue
        }
    }

    var darkBgHex: String {
        switch self {
        case .amazing: return "302B20"
        case .happy: return "352924"
        case .calm: return "232A27"
        case .neutral: return "2B2732"
        case .sad: return "232D38"
        case .anxious: return "2E2636"
        case .angry: return "362323"
        case .tired: return "292F32"
        }
    }

    var lightBgHex: String {
        switch self {
        case .amazing: return "FAF5E9"
        case .happy: return "FCF1EB"
        case .calm: return "EFF5F0"
        case .neutral: return "F4F1F6"
        case .sad: return "EFF3F7"
        case .anxious: return "F4EFF5"
        case .angry: return "F9EEEB"
        case .tired: return "F0F3F4"
        }
    }

    var mappedMoodType: MoodType {
        switch self {
        case .amazing, .happy, .calm: return .happy
        case .neutral: return .neutral
        case .sad, .anxious: return .sad
        case .angry: return .angry
        case .tired: return .sleepy
        }
    }

    var storageCustomEmoji: String? {
        switch self {
        case .amazing: return "🤩"
        case .calm: return "😌"
        case .anxious: return "😰"
        case .happy, .neutral, .sad, .angry, .tired: return nil
        }
    }
}

// MARK: - Custom Mood Personalization Profile (Backward-Compatible)
struct CustomMoodProfile: Codable, Identifiable, Equatable {
    var emoji: String
    var name: String
    var colorHex: String
    var shapeType: MoodShapeType
    var spectrumMoodRaw: String? = nil

    var id: String { emoji }

    var baseSpectrumMood: SpectrumMood {
        if let raw = spectrumMoodRaw, let sm = SpectrumMood(rawValue: raw) {
            return sm
        }
        switch shapeType {
        case .amazingBlossom: return .amazing
        case .happyCloud, .lovedHeart: return .happy
        case .calmOval: return .calm
        case .idleCircle, .neutralCircle: return .neutral
        case .sadTeardrop: return .sad
        case .anxiousWavy: return .anxious
        case .angryFlame: return .angry
        case .tiredPebble: return .tired
        }
    }

    var baseMood: MoodType {
        baseSpectrumMood.mappedMoodType
    }

    static let curatedMutedColors: [String] = [
        "D9B66F", "DC997D", "8EAD9C", "B2A5BD",
        "8299B1", "947E9F", "BE7265", "929EA3",
        "C78F99", "93AA8C", "C9AA78", "819FA4"
    ]

    static func defaultProfile(for emoji: String) -> CustomMoodProfile {
        if ["🤩", "🥳", "🏆", "💯", "✨", "🎉", "🔥", "🌟", "🙌", "🚀", "👏"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "F2C14E", shapeType: .amazingBlossom, spectrumMoodRaw: SpectrumMood.amazing.rawValue)
        }
        if ["😍", "🥰", "❤️", "💖", "💕", "🫶"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "E26D8A", shapeType: .lovedHeart, spectrumMoodRaw: SpectrumMood.happy.rawValue)
        }
        if ["😊", "😂", "😘", "😁", "😄", "🤗", "☀️", "💐", "😇"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "F08A65", shapeType: .happyCloud, spectrumMoodRaw: SpectrumMood.happy.rawValue)
        }
        if ["😌", "🧘", "🧘🏻‍♀️", "🧘‍♀️", "🧘‍♂️", "🌿", "🕊️", "🫧", "🌸", "🍵", "🌊", "🍃"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "5EB892", shapeType: .calmOval, spectrumMoodRaw: SpectrumMood.calm.rawValue)
        }
        if ["😰", "😨", "🫨", "🤯", "😵‍💫", "🌀", "😬", "😟", "😣"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "9B6FC7", shapeType: .anxiousWavy, spectrumMoodRaw: SpectrumMood.anxious.rawValue)
        }
        if ["😡", "🤬", "😤", "👿", "💢", "😠", "🗯️"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "D9383A", shapeType: .angryFlame, spectrumMoodRaw: SpectrumMood.angry.rawValue)
        }
        if ["😔", "😭", "💔", "🥺", "😢", "🥹", "😞", "😿", "🌧️", "🫂"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "5C92D1", shapeType: .sadTeardrop, spectrumMoodRaw: SpectrumMood.sad.rawValue)
        }
        if ["😴", "🥱", "🪫", "🛌", "🌙", "😪", "😩", "😫"].contains(emoji) {
            return CustomMoodProfile(emoji: emoji, name: "", colorHex: "7E93A6", shapeType: .tiredPebble, spectrumMoodRaw: SpectrumMood.tired.rawValue)
        }
        return CustomMoodProfile(emoji: emoji, name: "", colorHex: "9D8CD6", shapeType: .neutralCircle, spectrumMoodRaw: SpectrumMood.neutral.rawValue)
    }
}

// MARK: - Centralized MoodThemeManager (and legacy MoodSpectrumManager alias)
final class MoodThemeManager: ObservableObject {
    static let shared = MoodThemeManager()

    private static let customColorsKey = "moodSpectrumCustomHexColors"
    private static let customProfilesKey = "customMoodProfiles_v1"

    @Published var selectedMoodId: String? = nil
    @Published private(set) var customHexColors: [String: String]
    @Published private(set) var customProfiles: [String: CustomMoodProfile]

    private init() {
        self.customHexColors = UserDefaults.standard.dictionary(forKey: Self.customColorsKey) as? [String: String] ?? [:]
        if let data = UserDefaults.standard.data(forKey: Self.customProfilesKey),
           let decoded = try? JSONDecoder().decode([String: CustomMoodProfile].self, from: data) {
            self.customProfiles = decoded
        } else {
            self.customProfiles = [:]
        }
    }

    func color(for mood: SpectrumMood) -> Color {
        Color(hex: customHexColors[mood.rawValue] ?? mood.defaultHex)
    }

    func profile(forCustomEmoji emoji: String) -> CustomMoodProfile {
        customProfiles[emoji] ?? CustomMoodProfile.defaultProfile(for: emoji)
    }

    func saveCustomProfile(_ profile: CustomMoodProfile) {
        customProfiles[profile.emoji] = profile
        if let data = try? JSONEncoder().encode(customProfiles) {
            UserDefaults.standard.set(data, forKey: Self.customProfilesKey)
        }
    }

    func spectrumMood(for entry: MoodEntry) -> SpectrumMood {
        if let custom = entry.customEmoji,
           let match = SpectrumMood.allCases.first(where: { $0.emoji == custom }) {
            return match
        }
        switch entry.mood {
        case .happy: return .happy
        case .neutral: return .neutral
        case .sad: return .sad
        case .angry: return .angry
        case .sleepy: return .tired
        }
    }

    func color(for entry: MoodEntry) -> Color {
        if let custom = entry.customEmoji {
            if let match = SpectrumMood.allCases.first(where: { $0.emoji == custom }) {
                return color(for: match)
            }
            return Color(hex: profile(forCustomEmoji: custom).colorHex)
        }
        return color(for: spectrumMood(for: entry))
    }

    func activeAccent(isDark: Bool) -> Color {
        guard let id = selectedMoodId else {
            return isDark ? Color(hex: "B6C7AD") : Color(hex: "394D43")
        }
        if let sm = SpectrumMood(rawValue: id) {
            return color(for: sm)
        }
        return Color(hex: profile(forCustomEmoji: id).colorHex)
    }

    func activeBackgroundColor(isDark: Bool) -> Color {
        guard let id = selectedMoodId else {
            return isDark ? Color(hex: "232A27") : Color(hex: "F7F5F0")
        }
        if let sm = SpectrumMood(rawValue: id) {
            return Color(hex: isDark ? sm.darkBgHex : sm.lightBgHex)
        }
        let customColor = Color(hex: profile(forCustomEmoji: id).colorHex)
        return (isDark ? Color(hex: "232A27") : Color(hex: "F7F5F0"))
            .blended(with: customColor, amount: isDark ? 0.14 : 0.14)
    }

    func setColor(_ color: Color, for mood: SpectrumMood) {
        let hex = Self.hexString(from: color)
        customHexColors[mood.rawValue] = hex
        UserDefaults.standard.set(customHexColors, forKey: Self.customColorsKey)
    }

    func resetToDefaults() {
        customHexColors = [:]
        UserDefaults.standard.removeObject(forKey: Self.customColorsKey)
    }

    static func hexString(from color: Color) -> String {
        let uiColor = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}

typealias MoodSpectrumManager = MoodThemeManager

private extension Color {
    func blended(with other: Color, amount: CGFloat) -> Color {
        let u1 = UIColor(self)
        let u2 = UIColor(other)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        u1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        u2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(
            red: Double(r1 + (r2 - r1) * amount),
            green: Double(g1 + (g2 - g1) * amount),
            blue: Double(b1 + (b2 - b1) * amount)
        )
    }
}

// MARK: - Dynamic Mood-Tinted Editorial Background
struct MoodSpectrumBackground: View {
    let backgroundColor: Color
    let accentTint: Color?
    let isDark: Bool

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            if let tint = accentTint {
                RadialGradient(
                    colors: [
                        tint.opacity(isDark ? 0.22 : 0.20),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.5, y: 0.35),
                    startRadius: 20,
                    endRadius: 340
                )
                .ignoresSafeArea()
            }

            FinePaperGrainView(isDark: isDark)
        }
        .animation(.easeInOut(duration: 0.55), value: backgroundColor.description)
    }
}

// MARK: - Central Morphing Ceramic Mood Object
struct AnimatedMoodObjectView: View {
    let shapeType: MoodShapeType
    let color: Color
    let emoji: String?
    let moodName: String?
    let isDark: Bool
    var size: CGFloat = 124

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var breathPhase = false
    @State private var bounceScale: CGFloat = 1.0

    private var animConfig: MoodAnimationConfiguration {
        MoodAnimationConfiguration.config(for: shapeType)
    }

    private var isActiveAnimating: Bool {
        !reduceMotion && scenePhase == .active
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if shapeType == .anxiousWavy && isActiveAnimating {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                        let t = timeline.date.timeIntervalSinceReferenceDate * 1.4
                        ceramicShapeView(vector: MoodShapeDefinition.vector(for: shapeType, phase: t))
                    }
                } else {
                    ceramicShapeView(vector: MoodShapeDefinition.vector(for: shapeType))
                        .animation(reduceMotion ? nil : .spring(response: animConfig.morphDuration, dampingFraction: 0.82), value: shapeType)
                }

                if let emoji {
                    Text(emoji)
                        .font(.system(size: 46))
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(isActiveAnimating ? (breathPhase ? animConfig.scaleMax : animConfig.scaleMin) * bounceScale : 1.0)
            .offset(y: isActiveAnimating ? (breathPhase ? animConfig.verticalDrift : -animConfig.verticalDrift * 0.4) : 0)

            // Fixed-height mood name slot (prevents layout shifts between named & unnamed moods)
            Group {
                if let moodName, !moodName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(moodName)
                        .font(.system(size: 16, design: .serif))
                        .fontWeight(.medium)
                        .foregroundColor(isDark ? Color(hex: "F1EFE8") : Color(hex: "292D2B"))
                } else {
                    Text(" ")
                        .font(.system(size: 16, design: .serif))
                        .opacity(0)
                }
            }
            .frame(height: 22)
            .animation(.easeInOut(duration: 0.35), value: moodName ?? "")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            (moodName?.isEmpty == false ? moodName : nil)
                ?? (emoji.map { "Selected mood \($0)" })
                ?? "No mood selected"
        )
        .onAppear {
            restartBreathing()
        }
        .onChange(of: shapeType) { newType in
            restartBreathing()
            if newType == .happyCloud && !reduceMotion {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) {
                    bounceScale = 1.08
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                        bounceScale = 1.0
                    }
                }
            }
        }
        .onChange(of: scenePhase) { _ in
            restartBreathing()
        }
    }

    private func ceramicShapeView(vector: PolarVector32) -> some View {
        let shape = MorphingMoodShape(vector: vector)
        return shape
            .fill(
                RadialGradient(
                    colors: [
                        color.opacity(0.96),
                        color.opacity(0.86),
                        color.opacity(isDark ? 0.68 : 0.75)
                    ],
                    center: UnitPoint(x: 0.38, y: 0.32),
                    startRadius: 4,
                    endRadius: size * 0.72
                )
            )
            .overlay(
                shape.stroke(
                    isDark ? Color(hex: "F1EFE8").opacity(0.16) : Color(hex: "292D2B").opacity(0.08),
                    lineWidth: 1
                )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.24 : 0.07),
                radius: 8,
                x: 0,
                y: 4
            )
            .animation(.easeInOut(duration: 0.55), value: color.description)
    }

    private func restartBreathing() {
        breathPhase = false
        guard isActiveAnimating else { return }
        withAnimation(.easeInOut(duration: animConfig.breathDuration).repeatForever(autoreverses: true)) {
            breathPhase = true
        }
    }
}

// MARK: - Weekly Journal Matte Stones Strip
struct WeeklyMoodBubblesStrip: View {
    let entries: [MoodEntry]
    @ObservedObject var themeManager = MoodThemeManager.shared
    let isDark: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmerOffset: CGFloat = -1.3
    private let shimmerTimer = Timer.publish(every: 4.2, on: .main, in: .common).autoconnect()

    private var last7Days: [(date: Date, label: String, color: Color?)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"

        return (0..<7).reversed().map { offset in
            let day = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let dayEntries = entries.filter { cal.isDate($0.date, inSameDayAs: day) }
                .sorted { $0.date > $1.date }
            return (
                date: day,
                label: formatter.string(from: day),
                color: dayEntries.first.map { themeManager.color(for: $0) }
            )
        }
    }

    var body: some View {
        let theme: ThemeColors = isDark ? Color.darkTheme : Color.lightTheme
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("This Week")
                    .font(.system(.caption, design: .serif))
                    .fontWeight(.medium)
                    .foregroundColor(theme.textPrimary)
                Spacer()
                Text("Last 7 days")
                    .font(.system(size: 10, design: .default))
                    .foregroundColor(theme.textSecondary.opacity(0.8))
            }

            HStack(spacing: 0) {
                ForEach(last7Days, id: \.date) { item in
                    let isToday = Calendar.current.isDateInToday(item.date)
                    VStack(spacing: 3) {
                        if let stoneColor = item.color {
                            Circle()
                                .fill(stoneColor)
                                .frame(width: 18, height: 18)
                                .overlay(
                                    Circle()
                                        .stroke(isToday ? theme.textPrimary.opacity(0.45) : Color.clear, lineWidth: 1.2)
                                )
                        } else {
                            Circle()
                                .stroke(
                                    isToday ? theme.textPrimary.opacity(0.45) : theme.textSecondary.opacity(0.28),
                                    style: StrokeStyle(lineWidth: 1, dash: [2.5, 2.5])
                                )
                                .frame(width: 18, height: 18)
                        }

                        Text(item.label)
                            .font(.system(size: 9, design: .default))
                            .fontWeight(isToday ? .semibold : .regular)
                            .foregroundColor(isToday ? theme.textPrimary : theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 15)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 15)
                    .fill((isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9")).opacity(0.62))
                RoundedRectangle(cornerRadius: 15)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.14 : 0.45), Color.clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                RoundedRectangle(cornerRadius: 15)
                    .stroke(Color.white.opacity(isDark ? 0.16 : 0.60), lineWidth: 1)
            }
            .overlay(
                GeometryReader { geo in
                    LinearGradient(
                        colors: [
                            Color.clear,
                            Color(hex: "E8ECEE").opacity(isDark ? 0.22 : 0.45),
                            Color.white.opacity(isDark ? 0.30 : 0.60),
                            Color(hex: "E8ECEE").opacity(isDark ? 0.22 : 0.45),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: geo.size.width * 0.45)
                    .offset(x: shimmerOffset * geo.size.width)
                }
                .clipShape(RoundedRectangle(cornerRadius: 15))
                .allowsHitTesting(false)
            )
        )
        .onReceive(shimmerTimer) { _ in
            guard !reduceMotion else { return }
            shimmerOffset = -0.6
            withAnimation(.easeInOut(duration: 1.15)) {
                shimmerOffset = 1.4
            }
        }
    }
}

// MARK: - Mood Spectrum Color Customizer Sheet
struct MoodSpectrumCustomizerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var themeManager = MoodThemeManager.shared
    let isDark: Bool

    var body: some View {
        let theme: ThemeColors = isDark ? Color.darkTheme : Color.lightTheme
        NavigationStack {
            ZStack {
                (isDark ? Color(hex: "191E1C") : Color(hex: "F7F5F0"))
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(SpectrumMood.allCases) { mood in
                            let binding = Binding<Color>(
                                get: { themeManager.color(for: mood) },
                                set: { themeManager.setColor($0, for: mood) }
                            )
                            HStack(spacing: 12) {
                                Text(mood.emoji)
                                    .font(.system(size: 24))
                                Text(mood.name)
                                    .font(.system(.body, design: .serif))
                                    .fontWeight(.medium)
                                    .foregroundColor(theme.textPrimary)
                                Spacer()
                                ColorPicker("", selection: binding, supportsOpacity: false)
                                    .labelsHidden()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7"), lineWidth: 1)
                                    )
                            )
                        }

                        Button(action: {
                            themeManager.resetToDefaults()
                        }) {
                            Text("Reset Default Colors")
                                .font(.system(.subheadline, design: .default))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.accent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(isDark ? Color(hex: "303934") : Color(hex: "EDE9E1"))
                                )
                        }
                        .padding(.top, 8)
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Mood Palette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Custom Mood Editor View (Personalize Emoji, Name, Shape, Color)
struct CustomMoodEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var themeManager = MoodThemeManager.shared

    let emoji: String
    let isDark: Bool
    var onSave: (CustomMoodProfile) -> Void

    @State private var name: String = ""
    @State private var selectedCategory: SpectrumMood = .neutral
    @State private var selectedShape: MoodShapeType = .happyCloud
    @State private var selectedColorHex: String = "B2A5BD"
    @State private var customColor: Color = Color(hex: "B2A5BD")

    init(emoji: String, isDark: Bool, onSave: @escaping (CustomMoodProfile) -> Void) {
        self.emoji = emoji
        self.isDark = isDark
        self.onSave = onSave
        let existing = MoodThemeManager.shared.profile(forCustomEmoji: emoji)
        _name = State(initialValue: existing.name)
        _selectedCategory = State(initialValue: existing.baseSpectrumMood)
        _selectedShape = State(initialValue: existing.shapeType)
        _selectedColorHex = State(initialValue: existing.colorHex)
        _customColor = State(initialValue: Color(hex: existing.colorHex))
    }

    var body: some View {
        let theme: ThemeColors = isDark ? Color.darkTheme : Color.lightTheme
        NavigationStack {
            ZStack {
                (isDark ? Color(hex: "191E1C") : Color(hex: "F7F5F0"))
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        AnimatedMoodObjectView(
                            shapeType: selectedShape,
                            color: Color(hex: selectedColorHex),
                            emoji: emoji,
                            moodName: name,
                            isDark: isDark,
                            size: 108
                        )
                        .padding(.top, 8)

                        // Name field
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Mood Name")
                                .font(.system(.caption, design: .serif))
                                .foregroundColor(theme.textSecondary)
                            TextField("e.g. Loved, Energetic", text: $name)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7"), lineWidth: 1)
                                        )
                                )
                                .foregroundColor(theme.textPrimary)
                        }

                        // Mood Category (determines Insights & History classification)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Mood Category")
                                .font(.system(.caption, design: .serif))
                                .foregroundColor(theme.textSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(SpectrumMood.allCases) { sm in
                                        let isCat = selectedCategory == sm
                                        Button(action: {
                                            selectedCategory = sm
                                            selectedShape = sm.shapeType
                                            selectedColorHex = sm.defaultHex
                                            customColor = Color(hex: sm.defaultHex)
                                        }) {
                                            HStack(spacing: 5) {
                                                Text(sm.emoji)
                                                Text(sm.name)
                                                    .font(.system(size: 12, weight: isCat ? .semibold : .regular))
                                                    .foregroundColor(theme.textPrimary)
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .background(
                                                Capsule()
                                                    .fill(isCat ? Color(hex: sm.defaultHex).opacity(0.28) : (isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9")))
                                                    .overlay(
                                                        Capsule()
                                                            .stroke(isCat ? Color(hex: sm.defaultHex) : (isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7")), lineWidth: isCat ? 1.5 : 1)
                                                    )
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        // Shape Presets
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Ceramic Form")
                                .font(.system(.caption, design: .serif))
                                .foregroundColor(theme.textSecondary)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], spacing: 8) {
                                ForEach(MoodShapeType.selectablePresets) { shape in
                                    let active = selectedShape == shape
                                    Button(action: { selectedShape = shape }) {
                                        VStack(spacing: 4) {
                                            MorphingMoodShape(vector: MoodShapeDefinition.vector(for: shape))
                                                .fill(Color(hex: selectedColorHex).opacity(active ? 0.9 : 0.45))
                                                .frame(width: 28, height: 28)
                                            Text(shape.displayName)
                                                .font(.system(size: 11, design: .default))
                                                .foregroundColor(theme.textPrimary)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12)
                                                .fill(isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9"))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 12)
                                                        .stroke(active ? Color(hex: selectedColorHex) : (isDark ? Color(hex: "39423D") : Color(hex: "E3DFD7")), lineWidth: active ? 1.5 : 1)
                                                )
                                        )
                                    }
                                }
                            }
                        }

                        // Curated Muted Color Palette + Custom Picker
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Muted Color")
                                    .font(.system(.caption, design: .serif))
                                    .foregroundColor(theme.textSecondary)
                                Spacer()
                                ColorPicker("Custom", selection: $customColor, supportsOpacity: false)
                                    .labelsHidden()
                                    .onChange(of: customColor) { newColor in
                                        selectedColorHex = MoodThemeManager.hexString(from: newColor)
                                    }
                            }

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                                ForEach(CustomMoodProfile.curatedMutedColors, id: \.self) { hex in
                                    let active = selectedColorHex == hex
                                    Button(action: {
                                        selectedColorHex = hex
                                        customColor = Color(hex: hex)
                                    }) {
                                        Circle()
                                            .fill(Color(hex: hex))
                                            .frame(width: 34, height: 34)
                                            .overlay(
                                                Circle()
                                                    .stroke(theme.textPrimary, lineWidth: active ? 2 : 0)
                                                    .padding(-3)
                                            )
                                    }
                                }
                            }
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Personalize \(emoji)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let profile = CustomMoodProfile(
                            emoji: emoji,
                            name: trimmed,
                            colorHex: selectedColorHex,
                            shapeType: selectedShape,
                            spectrumMoodRaw: selectedCategory.rawValue
                        )
                        themeManager.saveCustomProfile(profile)
                        onSave(profile)
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Adaptive Polar-Coordinate Circular Mood Selector
struct MoodSelectorItem: Identifiable, Equatable {
    let id: String
    let emoji: String
    let displayName: String?
    let accentColor: Color
    let isCustom: Bool
}

enum WheelGearSoundStyle: String, CaseIterable, Identifiable {
    case bubble = "bubble"
    case wood = "wood"
    case ceramic = "ceramic"
    case bezel = "bezel"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bubble: return String(localized: "Soft Bubble")
        case .wood: return String(localized: "Warm Wood")
        case .ceramic: return String(localized: "Calm Pebble")
        case .bezel: return String(localized: "Velvet Tick")
        }
    }

    var icon: String {
        switch self {
        case .bubble: return "drop.fill"
        case .wood: return "leaf.fill"
        case .ceramic: return "circle.hexagongrid.fill"
        case .bezel: return "clock.arrow.circlepath"
        }
    }
}

/// Tactile mechanical gear-ratchet haptic & audio feedback engine for the Home mood wheel.
final class GearWheelFeedbackEngine {
    static let shared = GearWheelFeedbackEngine()
    static let soundStyleKey = "wheelGearSoundStyle"

    private let feedbackQueue = DispatchQueue(label: "com.moodflex.gearfeedback", qos: .userInteractive)
    private let rigidGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private var hapticEngine: CHHapticEngine?
    private var cachedPlayer: CHHapticPatternPlayer?
    private var clickPlayers: [AVAudioPlayer] = []
    private var nextPlayerIndex = 0
    private var isPrepared = false
    private var loadedStyle: WheelGearSoundStyle?
    private var lastTickTime: CFAbsoluteTime = 0
    private let minTickInterval: CFAbsoluteTime = 0.036

    var currentStyle: WheelGearSoundStyle {
        let raw = UserDefaults.standard.string(forKey: Self.soundStyleKey) ?? WheelGearSoundStyle.bubble.rawValue
        return WheelGearSoundStyle(rawValue: raw) ?? .bubble
    }

    private init() {}

    func prepare() {
        feedbackQueue.async { [weak self] in
            self?.prepareOnQueue()
        }
    }

    private func prepareOnQueue() {
        DispatchQueue.main.async { [weak self] in
            self?.rigidGenerator.prepare()
            self?.heavyGenerator.prepare()
        }

        let style = currentStyle
        if !isPrepared {
            isPrepared = true

            // Keep .ambient + .mixWithOthers so AirPods/Bluetooth headset routing stays intact
            let session = AVAudioSession.sharedInstance()
            if session.category != .playAndRecord {
                try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            }

            if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
                do {
                    let engine = try CHHapticEngine()
                    engine.playsHapticsOnly = true
                    engine.isAutoShutdownEnabled = true
                    engine.resetHandler = { [weak self] in
                        try? self?.hapticEngine?.start()
                    }
                    try engine.start()
                    self.hapticEngine = engine

                    let sharp = CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.78)
                        ],
                        relativeTime: 0
                    )
                    let body = CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.30)
                        ],
                        relativeTime: 0.005
                    )
                    let pattern = try CHHapticPattern(events: [sharp, body], parameters: [])
                    self.cachedPlayer = try engine.makePlayer(with: pattern)
                } catch {
                    self.hapticEngine = nil
                    self.cachedPlayer = nil
                }
            }
        }

        if loadedStyle != style {
            rebuildPlayers(for: style)
        }
    }

    func selectSoundStyle(_ style: WheelGearSoundStyle) {
        UserDefaults.standard.set(style.rawValue, forKey: Self.soundStyleKey)
        feedbackQueue.async { [weak self] in
            self?.rebuildPlayers(for: style)
            self?.lastTickTime = 0
            self?.playTickOnQueue()
        }
    }

    private func rebuildPlayers(for style: WheelGearSoundStyle) {
        loadedStyle = style
        let wavData = Self.makeMellowClickWAV(style: style)
        var players: [AVAudioPlayer] = []
        for _ in 0..<4 {
            if let player = try? AVAudioPlayer(data: wavData) {
                player.volume = 0.75
                player.prepareToPlay()
                players.append(player)
            }
        }
        clickPlayers = players
        nextPlayerIndex = 0
    }

    func playTick() {
        feedbackQueue.async { [weak self] in
            self?.playTickOnQueue()
        }
    }

    private func playTickOnQueue() {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastTickTime >= minTickInterval else { return }
        lastTickTime = now

        if !isPrepared || loadedStyle != currentStyle {
            prepareOnQueue()
        }

        // 1. Strong firm haptic without blocking the UI thread
        if let player = cachedPlayer {
            do {
                try player.start(atTime: 0)
            } catch {
                try? hapticEngine?.start()
                fireFallbackHaptics()
            }
        } else {
            fireFallbackHaptics()
        }

        // 2. Soft, pleasant mechanical sound routed cleanly to headset/speaker
        if !clickPlayers.isEmpty {
            let player = clickPlayers[nextPlayerIndex % clickPlayers.count]
            nextPlayerIndex += 1
            player.currentTime = 0
            player.play()
        }
    }

    private func fireFallbackHaptics() {
        DispatchQueue.main.async { [weak self] in
            self?.rigidGenerator.impactOccurred(intensity: 1.0)
            self?.heavyGenerator.impactOccurred(intensity: 1.0)
        }
    }

    private static func makeMellowClickWAV(style: WheelGearSoundStyle) -> Data {
        let sampleRate = 44100
        let duration = 0.032
        let sampleCount = Int(Double(sampleRate) * duration)
        var samples = [Int16](repeating: 0, count: sampleCount)

        for i in 0..<sampleCount {
            let t = Double(i) / Double(sampleRate)
            // Smooth 1.5ms fade-in prevents harsh digital click
            let attack = min(1.0, t / 0.0015)
            let mixed: Double
            switch style {
            case .bubble:
                // Soft water-bubble pop (warm upward sweep, zero harshness)
                let freq = 290.0 + (t / duration) * 190.0
                let env = exp(-t * 115.0)
                mixed = sin(2.0 * .pi * freq * t) * 0.52 * env * attack
            case .wood:
                // Warm marimba/wood notch
                let env1 = exp(-t * 125.0)
                let env2 = exp(-t * 85.0)
                mixed = (sin(2.0 * .pi * 245.0 * t) * 0.42 * env2
                    + sin(2.0 * .pi * 370.0 * t) * 0.28 * env1) * attack
            case .ceramic:
                // Calm matte ceramic pebble tap
                let env = exp(-t * 135.0)
                mixed = (sin(2.0 * .pi * 310.0 * t) * 0.40
                    + sin(2.0 * .pi * 175.0 * t) * 0.30) * env * attack
            case .bezel:
                // Soft velvet watch bezel tick
                let env1 = exp(-t * 160.0)
                let env2 = exp(-t * 100.0)
                mixed = (sin(2.0 * .pi * 460.0 * t) * 0.35 * env1
                    + sin(2.0 * .pi * 220.0 * t) * 0.30 * env2) * attack
            }
            let clamped = max(-1.0, min(1.0, mixed))
            samples[i] = Int16(clamped * Double(Int16.max))
        }

        var data = Data()
        let byteRate = UInt32(sampleRate * 2)
        let dataSize = UInt32(sampleCount * 2)
        let chunkSize = UInt32(36) + dataSize

        func appendU32(_ v: UInt32) {
            var le = v.littleEndian
            data.append(Data(bytes: &le, count: 4))
        }
        func appendU16(_ v: UInt16) {
            var le = v.littleEndian
            data.append(Data(bytes: &le, count: 2))
        }

        data.append(contentsOf: "RIFF".utf8)
        appendU32(chunkSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendU32(16)
        appendU16(1)
        appendU16(1)
        appendU32(UInt32(sampleRate))
        appendU32(byteRate)
        appendU16(2)
        appendU16(16)
        data.append(contentsOf: "data".utf8)
        appendU32(dataSize)
        samples.withUnsafeBufferPointer { buf in
            data.append(UnsafeBufferPointer(start: UnsafeRawPointer(buf.baseAddress!).assumingMemoryBound(to: UInt8.self), count: Int(dataSize)))
        }
        return data
    }
}

struct AdaptiveCircularMoodSelector<CenterContent: View>: View {
    let items: [MoodSelectorItem]
    let selectedId: String?
    let isDark: Bool
    var ringHeight: CGFloat = 256
    let centerContent: (_ objectSize: CGFloat) -> CenterContent
    let onSelect: (MoodSelectorItem) -> Void
    let onEditCustom: (String) -> Void
    let onRemoveCustom: (String) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wheelRotation: Double = 0
    @State private var dragStartAngle: Double? = nil
    @State private var lastWheelBase: Double = 0
    @State private var lastSampleAngle: Double = 0
    @State private var lastSampleTime: Date = Date()
    @State private var angularVelocity: Double = 0
    @State private var lastTickStep: Int = 0
    @State private var coastTimer: Timer? = nil
    @State private var heartbeatPhase: Bool = false

    private func computeLayout(in size: CGSize) -> (
        objectSize: CGFloat,
        ringSlots: [(item: MoodSelectorItem, offset: CGSize)]
    ) {
        let w = size.width
        let h = size.height
        let target: CGFloat = dynamicTypeSize.isAccessibilitySize ? 68 : 72
        let objectSize = min(max(min(w, h) * 0.34, 92), 118)

        // Reserve space for center object + label underneath (~22pt)
        let centerMaxRadius = (objectSize * 1.07) / 2.0
        let minR1 = centerMaxRadius + (target / 2.0) + 10.0
        let maxHalfW = (w / 2.0) - (target / 2.0) - 4.0
        let maxHalfH = (h / 2.0) - (target / 2.0) - 4.0

        let r1X = max(minR1, min(maxHalfW, minR1 + 34.0))
        let r1Y = max(minR1 * 0.92, min(maxHalfH, min(r1X * 0.95, minR1 + 28.0)))

        let avgR1 = (r1X + r1Y) / 2.0
        let circ1 = 2.0 * .pi * avgR1
        let maxRing1Capacity = min(11, max(4, Int(floor(circ1 / 52.0))))
        let visibleItems = Array(items.prefix(maxRing1Capacity))

        var placed: [(MoodSelectorItem, CGSize)] = []
        for (idx, item) in visibleItems.enumerated() {
            let angle = -.pi / 2.0 + wheelRotation + (Double(idx) / Double(max(visibleItems.count, 1))) * (2.0 * .pi)
            let x = CGFloat(cos(angle)) * r1X
            let y = CGFloat(sin(angle)) * r1Y
            placed.append((item, CGSize(width: x, height: y)))
        }

        return (objectSize, placed)
    }

    private func triggerGearTickIfNeeded(slotCount: Int) {
        let teethCount = max(slotCount, 12)
        let stepAngle = (2.0 * .pi) / Double(teethCount)
        let currentStep = Int(floor((wheelRotation + stepAngle * 0.5) / stepAngle))
        if currentStep != lastTickStep {
            lastTickStep = currentStep
            GearWheelFeedbackEngine.shared.playTick()
        }
    }

    private func stopCoasting() {
        coastTimer?.invalidate()
        coastTimer = nil
    }

    private func startCoasting(slotCount: Int) {
        stopCoasting()
        guard abs(angularVelocity) > 0.25 else { return }
        coastTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { timer in
            DispatchQueue.main.async {
                wheelRotation += angularVelocity / 60.0
                angularVelocity *= 0.92
                triggerGearTickIfNeeded(slotCount: slotCount)
                if abs(angularVelocity) < 0.08 {
                    timer.invalidate()
                    coastTimer = nil
                    angularVelocity = 0
                }
            }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let layout = computeLayout(in: geo.size)
            let ringHeight = geo.size.height
            let centerPt = CGPoint(x: geo.size.width / 2.0, y: ringHeight / 2.0)
            let slotCount = layout.ringSlots.count

            ZStack {
                // Center Morphing Mood Object + Label
                centerContent(layout.objectSize)
                    .offset(y: 4)

                // Pure Emoji Gear-Wheel Ring (free of + / ... clutter)
                ForEach(Array(layout.ringSlots.enumerated()), id: \.element.item.id) { idx, entry in
                    emojiButton(entry.item, isSelected: selectedId == entry.item.id, index: idx)
                        .offset(x: entry.offset.width, y: entry.offset.height)
                }
            }
            .frame(width: geo.size.width, height: ringHeight)
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        stopCoasting()
                        let dx = value.location.x - centerPt.x
                        let dy = value.location.y - centerPt.y
                        let currentAngle = atan2(dy, dx)
                        let now = Date()

                        if dragStartAngle == nil {
                            dragStartAngle = currentAngle
                            lastWheelBase = wheelRotation
                            lastSampleAngle = currentAngle
                            lastSampleTime = now
                            angularVelocity = 0
                        }
                        if let start = dragStartAngle {
                            var delta = currentAngle - start
                            if delta > .pi { delta -= 2 * .pi }
                            if delta < -.pi { delta += 2 * .pi }
                            wheelRotation = lastWheelBase + delta

                            var stepDelta = currentAngle - lastSampleAngle
                            if stepDelta > .pi { stepDelta -= 2 * .pi }
                            if stepDelta < -.pi { stepDelta += 2 * .pi }
                            let dt = now.timeIntervalSince(lastSampleTime)
                            if dt > 0.004 {
                                let instantVel = stepDelta / dt
                                angularVelocity = angularVelocity * 0.4 + min(max(instantVel, -14.0), 14.0) * 0.6
                                lastSampleAngle = currentAngle
                                lastSampleTime = now
                            }

                            triggerGearTickIfNeeded(slotCount: slotCount)
                        }
                    }
                    .onEnded { _ in
                        dragStartAngle = nil
                        startCoasting(slotCount: slotCount)
                    }
            )
        }
        .frame(minHeight: 160, maxHeight: ringHeight)
        .onAppear {
            GearWheelFeedbackEngine.shared.prepare()
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                heartbeatPhase = true
            }
        }
        .onDisappear {
            stopCoasting()
        }
    }

    @ViewBuilder
    private func emojiButton(_ item: MoodSelectorItem, isSelected: Bool, index: Int) -> some View {
        let pulseScale: CGFloat = reduceMotion ? 1.0 : (isSelected ? 1.12 : (heartbeatPhase ? (index.isMultiple(of: 2) ? 1.07 : 0.96) : (index.isMultiple(of: 2) ? 0.96 : 1.06)))
        let emojiFontSize: CGFloat = items.count <= 8 ? 58 : 50
        let base = Button(action: { onSelect(item) }) {
            Text(item.emoji)
                .font(.system(size: emojiFontSize))
                .frame(width: 72, height: 72)
                .background(
                    Circle()
                        .fill(isSelected ? item.accentColor.opacity(isDark ? 0.28 : 0.24) : Color.clear)
                        .overlay(
                            Circle()
                                .stroke(isSelected ? item.accentColor.opacity(0.85) : Color.clear, lineWidth: 1.6)
                        )
                )
                .scaleEffect(pulseScale)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.displayName ?? item.emoji)
        .accessibilityAddTraits(isSelected ? .isSelected : [])

        if item.isCustom {
            base.contextMenu {
                Button {
                    onEditCustom(item.emoji)
                } label: {
                    Label("Personalize", systemImage: "paintbrush")
                }
                Button(role: .destructive) {
                    onRemoveCustom(item.emoji)
                } label: {
                    Label("Remove Emoji", systemImage: "trash")
                }
            }
        } else {
            base
        }
    }
}

// MARK: - Mood Overflow Grid Picker Sheet
struct MoodOverflowPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let items: [MoodSelectorItem]
    let selectedId: String?
    let isDark: Bool
    let onSelect: (MoodSelectorItem) -> Void
    let onEditCustom: (String) -> Void
    let onRemoveCustom: (String) -> Void

    var body: some View {
        let theme: ThemeColors = isDark ? Color.darkTheme : Color.lightTheme
        NavigationStack {
            ZStack {
                (isDark ? Color(hex: "191E1C") : Color(hex: "F7F5F0"))
                    .ignoresSafeArea()

                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                        ForEach(items) { item in
                            let isSelected = selectedId == item.id
                            Button(action: {
                                onSelect(item)
                                dismiss()
                            }) {
                                VStack(spacing: 4) {
                                    Text(item.emoji)
                                        .font(.system(size: 30))
                                    if let name = item.displayName, !name.isEmpty {
                                        Text(name)
                                            .font(.system(size: 11, design: .default))
                                            .foregroundColor(theme.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 60)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(isSelected ? item.accentColor.opacity(0.22) : (isDark ? Color(hex: "242B27") : Color(hex: "FFFDF9")))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14)
                                                .stroke(isSelected ? item.accentColor : Color.clear, lineWidth: 1.5)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if item.isCustom {
                                    Button {
                                        onEditCustom(item.emoji)
                                    } label: {
                                        Label("Personalize", systemImage: "paintbrush")
                                    }
                                    Button(role: .destructive) {
                                        onRemoveCustom(item.emoji)
                                    } label: {
                                        Label("Remove Emoji", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("All Moods")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
