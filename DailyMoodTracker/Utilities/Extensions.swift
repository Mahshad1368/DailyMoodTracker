//
//  Extensions.swift
//  DailyMoodTracker
//
//  Utility extensions for Color, View, and Date
//

import SwiftUI

// MARK: - Color Extension for Hex Support
extension Color {
    /// Initialize Color from hex string (e.g., "FFB3BA" or "#FFB3BA")
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    // MARK: - Dark Theme Colors
    static let darkTheme = DarkThemeColors()

    struct DarkThemeColors {
        // Dark Mode — Soft Smoked Olive (2-3 shades lighter)
        let bgDark = Color(hex: "232A27")           // Soft Smoked Olive
        let bgDarker = Color(hex: "232A27")         // Soft Smoked Olive

        // Text colors - Pearl & Silver Sage
        let textPrimary = Color(hex: "F1EFE8")      // Pearl
        let textSecondary = Color(hex: "B3BCB5")    // Silver Sage

        // Accent colors - Soft Pistachio
        let accent = Color(hex: "B6C7AD")           // Soft Pistachio
        let accentLight = Color(hex: "8FA387")      // Muted Sage

        // Card backgrounds - Elevated Moss
        let cardBg = Color(hex: "2D3631")           // Elevated Moss

        // Create gradient
        var backgroundGradient: LinearGradient {
            LinearGradient(
                colors: [bgDark, bgDarker],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    // MARK: - Light Theme Colors
    static let lightTheme = LightThemeColors()

    struct LightThemeColors {
        // Light Mode — Warm Porcelain
        let bgLight = Color(hex: "F7F5F0")          // Warm Porcelain
        let bgLighter = Color(hex: "EDE9E1")        // Oat Milk

        // Text colors - Soft Ink & Warm Graphite
        let textPrimary = Color(hex: "292D2B")      // Soft Ink
        let textSecondary = Color(hex: "686C68")    // Warm Graphite

        // Accent colors - Deep Olive
        let accent = Color(hex: "394D43")           // Deep Olive
        let accentLight = Color(hex: "556B5F")      // Muted Olive

        // Card backgrounds - Ivory
        let cardBg = Color(hex: "FFFDF9")           // Ivory

        // Create gradient
        var backgroundGradient: LinearGradient {
            LinearGradient(
                colors: [bgLight, bgLighter],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // MARK: - Dynamic Theme (switches based on setting)
    static func appTheme(isDark: Bool) -> ThemeColors {
        return isDark ? DarkThemeColors() : LightThemeColors()
    }
}

// MARK: - Theme Colors Protocol
protocol ThemeColors {
    var backgroundGradient: LinearGradient { get }
    var textPrimary: Color { get }
    var textSecondary: Color { get }
    var accent: Color { get }
    var accentLight: Color { get }
    var cardBg: Color { get }
}

extension Color.DarkThemeColors: ThemeColors {}
extension Color.LightThemeColors: ThemeColors {}

// MARK: - View Extension for Glassmorphism Effect
extension View {
    /// Apply glassmorphism effect with frosted glass appearance
    func glassEffect() -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.1), radius: 20, x: 0, y: 10)
            )
    }

    /// Apply glassmorphism with custom corner radius
    func glassEffect(cornerRadius: CGFloat) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.1), radius: 20, x: 0, y: 10)
            )
    }

    /// Apply dark glassmorphism effect
    func darkGlassEffect() -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(.thinMaterial)
                    .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
            )
    }
}

// MARK: - Date Extension for Time of Day
extension Date {
    /// Returns the time period of the day
    enum TimeOfDay {
        case morning    // 6am - 12pm
        case afternoon  // 12pm - 6pm
        case evening    // 6pm - 10pm
        case night      // 10pm - 6am

        var emoji: String {
            switch self {
            case .morning: return "🌅"
            case .afternoon: return "☀️"
            case .evening: return "🌙"
            case .night: return "🌙"
            }
        }
    }

    /// Get the current time of day
    var timeOfDay: TimeOfDay {
        let hour = Calendar.current.component(.hour, from: self)
        switch hour {
        case 6..<12: return .morning
        case 12..<18: return .afternoon
        case 18..<22: return .evening
        default: return .night
        }
    }

    /// Get a personalized greeting based on time of day
    var greeting: String {
        switch timeOfDay {
        case .morning: return L10n.string("Good morning")
        case .afternoon: return L10n.string("Good afternoon")
        case .evening: return L10n.string("Good evening")
        case .night: return L10n.string("Good night")
        }
    }

    /// Returns formatted date string like "Tuesday, 28 May"
    var friendlyDateString: String {
        let formatter = DateFormatter()
        formatter.calendar = AppLanguage.currentCalendar
        formatter.locale = AppLanguage.currentLocale
        formatter.dateFormat = "EEEE, d MMMM"
        return formatter.string(from: self)
    }
}

// MARK: - MoodType Extension for Gradients
extension MoodType {
    /// Gradient colors for each mood
    var gradientColors: [Color] {
        switch self {
        case .happy:
            return [Color(hex: "FFD93D"), Color(hex: "FFA500")]
        case .neutral:
            return [Color(hex: "4ECDC4"), Color(hex: "44A08D")]
        case .sad:
            return [Color(hex: "667EEA"), Color(hex: "764BA2")]
        case .angry:
            return [Color(hex: "FF6B9D"), Color(hex: "C06C84")]
        case .sleepy:
            return [Color(hex: "A8EDEA"), Color(hex: "7F7FD5")]
        }
    }

    /// Linear gradient for mood
    var gradient: LinearGradient {
        LinearGradient(
            colors: gradientColors,
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case de = "de"
    case fa = "fa"
    case en = "en"

    static let storageKey = "appLanguage"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .de: return "Deutsch"
        case .fa: return "فارسی"
        case .en: return "English"
        }
    }

    var shortCode: String {
        switch self {
        case .de: return "de"
        case .fa: return "fa"
        case .en: return "en"
        }
    }

    static var defaultCode: String {
        if let preferred = Locale.preferredLanguages.first?.prefix(2).lowercased(),
           ["de", "fa", "en"].contains(preferred) {
            return preferred
        }
        return "en"
    }

    private static let languageLock = NSRecursiveLock()
    private static var overrideCode: String? = nil

    static var currentCode: String {
        languageLock.lock()
        let overridden = overrideCode
        languageLock.unlock()
        if let overridden { return overridden }
        return UserDefaults.standard.string(forKey: storageKey) ?? defaultCode
    }

    static func withTemporaryLanguage<T>(_ code: String, perform: () -> T) -> T {
        languageLock.lock()
        let previous = overrideCode
        overrideCode = code
        defer {
            overrideCode = previous
            languageLock.unlock()
        }
        return perform()
    }

    static var currentLocale: Locale {
        Locale(identifier: currentCode)
    }

    static var currentCalendar: Calendar {
        if currentCode == AppLanguage.fa.rawValue {
            var cal = Calendar(identifier: .persian)
            cal.locale = Locale(identifier: "fa_IR")
            cal.firstWeekday = 7 // Saturday
            return cal
        }
        var cal = Calendar.current
        cal.locale = currentLocale
        return cal
    }

    static func localizedYearString(_ year: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = currentLocale
        formatter.usesGroupingSeparator = false
        return formatter.string(from: NSNumber(value: year)) ?? String(year)
    }
}

enum L10n {
    static var currentBundle: Bundle {
        let code = AppLanguage.currentCode
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: currentBundle, locale: AppLanguage.currentLocale)
    }

    static func format(_ key: String, _ args: CVarArg...) -> String {
        let format = currentBundle.localizedString(forKey: key, value: nil, table: nil)
        return String(format: format, locale: AppLanguage.currentLocale, arguments: args)
    }
}

enum AppFont {
    static let persianFontName = "Vazirmatn-Regular"
    static let englishDesign: Font.Design = .default
    static let germanDesign: Font.Design = .default

    private static var isPersian: Bool {
        AppLanguage.currentCode == AppLanguage.fa.rawValue
    }

    private static func persianFontName(for weight: Font.Weight) -> String {
        switch weight {
        case .bold, .heavy, .black:
            return "Vazirmatn-Bold"
        case .semibold:
            return "Vazirmatn-SemiBold"
        case .medium:
            return "Vazirmatn-Medium"
        default:
            return "Vazirmatn-Regular"
        }
    }

    private static var activeDesign: Font.Design {
        switch AppLanguage.currentCode {
        case AppLanguage.de.rawValue: return germanDesign
        default: return englishDesign
        }
    }

    static func font(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        if isPersian {
            return .custom(persianFontName(for: weight), size: size)
        }
        let resolvedDesign = (design == .default) ? activeDesign : design
        return .system(size: size, weight: weight, design: resolvedDesign)
    }

    static func largeTitle(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 34, weight: weight, design: design)
    }

    static func title(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 28, weight: weight, design: design)
    }

    static func title2(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 22, weight: weight, design: design)
    }

    static func title3(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 20, weight: weight, design: design)
    }

    static func headline(weight: Font.Weight = .semibold, design: Font.Design = .default) -> Font {
        font(size: 17, weight: weight, design: design)
    }

    static func subheadline(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 15, weight: weight, design: design)
    }

    static func body(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 17, weight: weight, design: design)
    }

    static func callout(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 16, weight: weight, design: design)
    }

    static func footnote(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 13, weight: weight, design: design)
    }

    static func caption(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 12, weight: weight, design: design)
    }

    static func caption2(weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        font(size: 11, weight: weight, design: design)
    }

    static func tabBarUIFont() -> UIFont {
        if isPersian, let custom = UIFont(name: "Vazirmatn-Medium", size: 10) {
            return custom
        }
        return UIFont.systemFont(ofSize: 10, weight: .medium)
    }

    static func applyGlobalUIKitAppearance() {
        let navBarAppearance = UINavigationBar.appearance()
        if isPersian,
           let titleFont = UIFont(name: "Vazirmatn-SemiBold", size: 17),
           let largeTitleFont = UIFont(name: "Vazirmatn-Bold", size: 32) {
            navBarAppearance.titleTextAttributes = [.font: titleFont]
            navBarAppearance.largeTitleTextAttributes = [.font: largeTitleFont]
        } else {
            navBarAppearance.titleTextAttributes = [:]
            navBarAppearance.largeTitleTextAttributes = [:]
        }

        let tabFont = tabBarUIFont()
        let tabItemAppearance = UITabBarItem.appearance()
        tabItemAppearance.setTitleTextAttributes([.font: tabFont], for: .normal)
        tabItemAppearance.setTitleTextAttributes([.font: tabFont], for: .selected)
    }
}

extension Font {
    static func moodDisplay(size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        if AppLanguage.currentCode == AppLanguage.fa.rawValue {
            return AppFont.font(size: size, weight: weight)
        }
        return .system(size: size, weight: weight, design: .serif)
    }
}
