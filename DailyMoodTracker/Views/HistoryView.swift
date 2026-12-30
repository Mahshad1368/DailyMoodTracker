//
//  HistoryView.swift
//  DailyMoodTracker
//
//  Calendar-based view showing mood entries by month - Redesigned with dark theme
//  Supports multiple entries per day
//

import SwiftUI
import AVFoundation

// Make Date identifiable for sheet(item:) modifier
extension Date: Identifiable {
    public var id: TimeInterval {
        self.timeIntervalSince1970
    }
}

struct HistoryView: View {
    @EnvironmentObject var dataManager: DataManager
    @AppStorage("darkModeEnabled") private var isDarkMode: Bool = true
    @State private var currentDate = Date()
    @State private var selectedDate: Date?
    @State private var showingMonthYearPicker = false
    @State private var isYearlyCalendar = false
    @State private var viewMode: ViewMode = .calendar
    @State private var searchText: String = ""
    @State private var filterMood: SpectrumMoodCategory? = nil
    @State private var filterTag: MoodTag? = nil

    enum ViewMode {
        case calendar
        case heatmap
        case search
        case memories
    }

    private var memoryPhotoEntries: [MoodEntry] {
        dataManager.entries.filter { $0.hasPhoto }
    }

    private var onThisDayEntries: [MoodEntry] {
        let cal = AppLanguage.currentCalendar
        let today = Date()
        let todayDay = cal.component(.day, from: today)
        return dataManager.entries.filter { entry in
            !cal.isDateInToday(entry.date) && cal.component(.day, from: entry.date) == todayDay
        }
    }

    private var filteredEntries: [MoodEntry] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return dataManager.entries.filter { entry in
            let resolved = entry.resolvedMood
            let matchesMood = filterMood == nil || resolved.spectrumCategory == filterMood
            let matchesTag = filterTag == nil || entry.tags.contains(filterTag!)
            let matchesText = trimmed.isEmpty
                || entry.note.localizedCaseInsensitiveContains(trimmed)
                || resolved.displayName.localizedCaseInsensitiveContains(trimmed)
                || resolved.spectrumCategory.displayName.localizedCaseInsensitiveContains(trimmed)
                || entry.tags.contains { $0.name.localizedCaseInsensitiveContains(trimmed) }
            return matchesMood && matchesTag && matchesText
        }
    }

    private var calendar: Calendar { AppLanguage.currentCalendar }
    private var daysOfWeek: [String] {
        switch AppLanguage.currentCode {
        case AppLanguage.fa.rawValue:
            return ["ش", "ی", "د", "س", "چ", "پ", "ج"]
        case AppLanguage.de.rawValue:
            return ["S", "M", "D", "M", "D", "F", "S"]
        default:
            return ["S", "M", "T", "W", "T", "F", "S"]
        }
    }

    private var theme: ThemeColors {
        isDarkMode ? Color.darkTheme : Color.lightTheme
    }

    // Check if currently viewing the current month
    private var isCurrentMonth: Bool {
        calendar.isDate(currentDate, equalTo: Date(), toGranularity: .month)
    }

    var body: some View {
        ZStack {
            // Dynamic theme gradient background
            DarkThemeBackground(isDark: isDarkMode)

            VStack(spacing: 0) {
                // Header
                Text("Your Mood Journey")
                    .font(AppFont.largeTitle(design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 25)
                    .padding(.top, 20)
                    .padding(.bottom, 15)

                // Month / Year Navigation
                HStack {
                    Button(action: {
                        if isYearlyCalendar {
                            changeYear(by: -1)
                        } else {
                            previousMonth()
                        }
                    }) {
                        Image(systemName: "chevron.backward")
                            .font(.title3)
                            .foregroundColor(theme.textPrimary)
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Button(action: { showingMonthYearPicker = true }) {
                            HStack(spacing: 5) {
                                Text(isYearlyCalendar ? AppLanguage.localizedYearString(calendar.component(.year, from: currentDate)) : monthYearString(from: currentDate))
                                    .font(AppFont.title3(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(theme.accent)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill((isDarkMode ? Color.white : Color.black).opacity(0.06))
                            )
                        }

                        if viewMode == .calendar {
                            Button(action: {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    isYearlyCalendar.toggle()
                                }
                            }) {
                                Text(isYearlyCalendar ? "Month" : "Year")
                                    .font(AppFont.caption2(design: .rounded))
                                    .fontWeight(.bold)
                                    .foregroundColor(theme.accent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(theme.accent.opacity(0.16)))
                            }
                        }

                        // Today button - shows when not viewing current month
                        if !isCurrentMonth {
                            Button(action: jumpToToday) {
                                Text("Today")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.bold)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(theme.accent)
                                    )
                            }
                        }
                    }

                    Spacer()

                    Button(action: {
                        if isYearlyCalendar {
                            changeYear(by: 1)
                        } else {
                            nextMonth()
                        }
                    }) {
                        Image(systemName: "chevron.forward")
                            .font(.title3)
                            .foregroundColor(theme.textPrimary)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 20)

                // Main Card with Toggle and Content
                DarkThemeCard(padding: 20, isDark: isDarkMode) {
                    VStack(spacing: 20) {
                        // Calendar/Heatmap/Search Toggle
                        HStack(spacing: 0) {
                            // Calendar Button
                            Button(action: { viewMode = .calendar }) {
                                Text("Calendar")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.medium)
                                    .foregroundColor(viewMode == .calendar ? (isDarkMode ? Color(hex: "0B0B14") : Color.lightTheme.bgLight) : theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(viewMode == .calendar ? (isDarkMode ? theme.accent : theme.textPrimary) : Color.clear)
                                    )
                            }

                            // Heatmap Button
                            Button(action: { viewMode = .heatmap }) {
                                Text("Heatmap")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.medium)
                                    .foregroundColor(viewMode == .heatmap ? (isDarkMode ? Color(hex: "0B0B14") : Color.lightTheme.bgLight) : theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(viewMode == .heatmap ? (isDarkMode ? theme.accent : theme.textPrimary) : Color.clear)
                                    )
                            }

                            // Search Button
                            Button(action: { viewMode = .search }) {
                                Text("Search")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.medium)
                                    .foregroundColor(viewMode == .search ? (isDarkMode ? Color(hex: "0B0B14") : Color.lightTheme.bgLight) : theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(viewMode == .search ? (isDarkMode ? theme.accent : theme.textPrimary) : Color.clear)
                                    )
                            }

                            // Memories Button
                            Button(action: { viewMode = .memories }) {
                                Text("Memories")
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.medium)
                                    .foregroundColor(viewMode == .memories ? (isDarkMode ? Color(hex: "0B0B14") : Color.lightTheme.bgLight) : theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(viewMode == .memories ? (isDarkMode ? theme.accent : theme.textPrimary) : Color.clear)
                                    )
                            }
                        }
                        .padding(4)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill((isDarkMode ? Color.black : Color.gray).opacity(0.3))
                        )

                        // Content based on view mode
                        if viewMode == .calendar {
                            Group {
                                if isYearlyCalendar {
                                    YearCalendarView(
                                        year: calendar.component(.year, from: currentDate),
                                        entries: dataManager.entries,
                                        isDark: isDarkMode
                                    ) { selectedMonthDate in
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                            currentDate = selectedMonthDate
                                            isYearlyCalendar = false
                                        }
                                    }
                                } else {
                                    VStack(spacing: 15) {
                                        // Days of Week Header
                                        HStack(spacing: 0) {
                                            ForEach(Array(daysOfWeek.enumerated()), id: \.offset) { _, day in
                                                Text(day)
                                                    .font(AppFont.caption(design: .rounded))
                                                    .fontWeight(.semibold)
                                                    .foregroundColor(theme.textSecondary)
                                                    .frame(maxWidth: .infinity)
                                            }
                                        }

                                        // Calendar Grid
                                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 12) {
                                            ForEach(generateCalendarDays(), id: \.self) { date in
                                                if let date = date {
                                                    EnhancedCalendarDayView(
                                                        date: date,
                                                        isCurrentMonth: calendar.isDate(date, equalTo: currentDate, toGranularity: .month),
                                                        entries: getEntries(for: date),
                                                        isToday: calendar.isDateInToday(date),
                                                        isDark: isDarkMode
                                                    )
                                                    .onTapGesture {
                                                        let entries = getEntries(for: date)
                                                        if !entries.isEmpty {
                                                            selectedDate = date
                                                        }
                                                    }
                                                } else {
                                                    Color.clear
                                                        .frame(height: 50)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .gesture(
                                MagnificationGesture()
                                    .onEnded { scale in
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                            if scale < 0.85 {
                                                isYearlyCalendar = true
                                            } else if scale > 1.15 {
                                                isYearlyCalendar = false
                                            }
                                        }
                                    }
                            )
                        } else if viewMode == .heatmap {
                            // Heatmap View
                            MoodHeatmapView(
                                currentDate: currentDate,
                                entries: dataManager.entries,
                                isDark: isDarkMode,
                                onDateTap: { date in
                                    let entries = getEntries(for: date)
                                    if !entries.isEmpty {
                                        selectedDate = date
                                    }
                                }
                            )
                        } else if viewMode == .search {
                            // Search & Filter View
                            VStack(spacing: 12) {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass")
                                        .foregroundColor(theme.textSecondary)
                                    TextField("Search notes, moods, tags...", text: $searchText)
                                        .textFieldStyle(.plain)
                                        .foregroundColor(theme.textPrimary)
                                    if !searchText.isEmpty {
                                        Button(action: { searchText = "" }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(theme.textSecondary)
                                        }
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill((isDarkMode ? Color.black : Color.gray).opacity(0.2))
                                )

                                // Mood Filter Chips
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(SpectrumMoodCategory.allCases) { category in
                                            let selected = filterMood == category
                                            Button(action: {
                                                filterMood = selected ? nil : category
                                            }) {
                                                Text("\(category.emoji) \(category.displayName)")
                                                    .font(AppFont.caption(design: .rounded))
                                                    .foregroundColor(selected ? .white : theme.textSecondary)
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 6)
                                                    .background(
                                                        Capsule().fill(selected ? category.mutedAccentColor : (isDarkMode ? Color.white : Color.black).opacity(0.08))
                                                    )
                                            }
                                        }
                                    }
                                }

                                // Results List
                                if filteredEntries.isEmpty {
                                    Text("No matching mood entries")
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                        .padding(.vertical, 30)
                                } else {
                                    ScrollView {
                                        LazyVStack(spacing: 10) {
                                            ForEach(filteredEntries) { entry in
                                                Button(action: {
                                                    selectedDate = entry.date
                                                }) {
                                                    HStack(spacing: 12) {
                                                        MoodEmojiView(emoji: entry.displayEmoji, size: 30)

                                                        VStack(alignment: .leading, spacing: 3) {
                                                            HStack {
                                                                Text(entry.resolvedMood.displayName)
                                                                    .font(AppFont.subheadline(design: .rounded))
                                                                    .fontWeight(.semibold)
                                                                    .foregroundColor(theme.textPrimary)
                                                                Spacer()
                                                                Text(entry.formattedDateTime)
                                                                    .font(AppFont.caption2(design: .rounded))
                                                                    .foregroundColor(theme.textSecondary)
                                                            }

                                                            if !entry.note.isEmpty {
                                                                Text(entry.note)
                                                                    .font(AppFont.caption(design: .rounded))
                                                                    .foregroundColor(theme.textSecondary)
                                                                    .lineLimit(1)
                                                            }
                                                        }
                                                    }
                                                    .padding(12)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 12)
                                                            .fill((isDarkMode ? Color.white : Color.black).opacity(0.06))
                                                    )
                                                }
                                            }
                                        }
                                    }
                                    .frame(maxHeight: 300)
                                }
                            }
                        } else {
                            // Memories & "On This Day" View
                            VStack(alignment: .leading, spacing: 14) {
                                // On This Day Flashback
                                if let flashback = onThisDayEntries.first ?? dataManager.entries.first(where: { !calendar.isDateInToday($0.date) && $0.mood == .happy }) {
                                    Button(action: { selectedDate = flashback.date }) {
                                        HStack(spacing: 12) {
                                            MoodEmojiView(emoji: flashback.displayEmoji, size: 34)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(onThisDayEntries.isEmpty ? "Happy Flashback" : "On This Day")
                                                    .font(AppFont.caption(design: .rounded))
                                                    .fontWeight(.bold)
                                                    .foregroundColor(theme.accent)
                                                Text(flashback.note.isEmpty ? flashback.resolvedMood.displayName : flashback.note)
                                                    .font(AppFont.subheadline(design: .rounded))
                                                    .foregroundColor(theme.textPrimary)
                                                    .lineLimit(2)
                                                Text(flashback.formattedDate)
                                                    .font(AppFont.caption2(design: .rounded))
                                                    .foregroundColor(theme.textSecondary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.forward")
                                                .font(.caption)
                                                .foregroundColor(theme.textSecondary)
                                        }
                                        .padding(12)
                                        .background(
                                            RoundedRectangle(cornerRadius: 14)
                                                .fill(theme.accent.opacity(0.14))
                                        )
                                    }
                                }

                                // Photo Memory Wall
                                Text("Photo Memory Wall")
                                    .font(AppFont.subheadline(design: .rounded))
                                    .fontWeight(.semibold)
                                    .foregroundColor(theme.textPrimary)

                                if memoryPhotoEntries.isEmpty {
                                    VStack(spacing: 8) {
                                        Image(systemName: "photo.on.rectangle.angled")
                                            .font(.system(size: 30))
                                            .foregroundColor(theme.textSecondary.opacity(0.6))
                                        Text("Attach photos to your moods to build your memory wall")
                                            .font(AppFont.caption(design: .rounded))
                                            .foregroundColor(theme.textSecondary)
                                            .multilineTextAlignment(.center)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 24)
                                } else {
                                    ScrollView {
                                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                            ForEach(memoryPhotoEntries) { entry in
                                                if let photoData = entry.resolvedPhotoData,
                                                   let uiImage = UIImage(data: photoData) {
                                                    Button(action: { selectedDate = entry.date }) {
                                                        ZStack(alignment: .bottomLeading) {
                                                            Image(uiImage: uiImage)
                                                                .resizable()
                                                                .scaledToFill()
                                                                .frame(height: 95)
                                                                .clipShape(RoundedRectangle(cornerRadius: 10))

                                                            MoodEmojiView(emoji: entry.displayEmoji, size: 20)
                                                                .padding(4)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    .frame(maxHeight: 260)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)

                Spacer()
            }
            .sheet(item: $selectedDate) { date in
                EnhancedDateDetailSheet(
                    date: date,
                    entries: getEntries(for: date),
                    isDark: isDarkMode,
                    onDelete: { entry in
                        dataManager.deleteEntry(entry)
                    }
                )
                .environmentObject(dataManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingMonthYearPicker) {
                MonthYearPickerSheet(
                    selectedDate: $currentDate,
                    isDark: isDarkMode
                )
                .presentationDetents([.height(340)])
                .presentationDragIndicator(.visible)
            }
            .onAppear {
                viewMode = .calendar
            }
        }
    }

    // MARK: - Helper Functions

    private func monthYearString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = AppLanguage.currentCalendar
        formatter.locale = AppLanguage.currentLocale
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: date)
    }

    private func previousMonth() {
        if let newDate = calendar.date(byAdding: .month, value: -1, to: currentDate) {
            currentDate = newDate
        }
    }

    private func nextMonth() {
        if let newDate = calendar.date(byAdding: .month, value: 1, to: currentDate) {
            currentDate = newDate
        }
    }

    private func jumpToToday() {
        currentDate = Date()
    }

    private func generateCalendarDays() -> [Date?] {
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: currentDate)),
              let monthRange = calendar.range(of: .day, in: .month, for: currentDate) else {
            return []
        }

        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let daysInMonth = monthRange.count

        var days: [Date?] = []

        // Add empty days before the first day of the month
        let leadingEmptyDays = (firstWeekday - calendar.firstWeekday + 7) % 7
        for _ in 0..<leadingEmptyDays {
            days.append(nil)
        }

        // Add all days in the month
        for day in 1...daysInMonth {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) {
                days.append(date)
            }
        }

        return days
    }

    private func changeYear(by delta: Int) {
        if let newDate = calendar.date(byAdding: .year, value: delta, to: currentDate) {
            currentDate = newDate
        }
    }

    private func getEntries(for date: Date) -> [MoodEntry] {
        return dataManager.getEntries(for: date)
    }
}

// MARK: - Yearly Calendar View (Google-style 12-month overview)
struct YearCalendarView: View {
    let year: Int
    let entries: [MoodEntry]
    let isDark: Bool
    let onSelectMonth: (Date) -> Void

    private var calendar: Calendar { AppLanguage.currentCalendar }
    private var shortMonths: [String] { calendar.shortMonthSymbols }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(1...12, id: \.self) { month in
                    let monthDate = makeMonthDate(year: year, month: month)
                    let monthEntries = entriesForMonth(year: year, month: month)
                    let isCurrent = calendar.isDate(monthDate, equalTo: Date(), toGranularity: .month)

                    Button(action: { onSelectMonth(monthDate) }) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(shortMonths[month - 1])
                                    .font(AppFont.caption(design: .rounded))
                                    .fontWeight(.bold)
                                    .foregroundColor(isCurrent ? theme.accent : theme.textPrimary)
                                Spacer()
                                if !monthEntries.isEmpty {
                                    Text("\(monthEntries.count)")
                                        .font(AppFont.font(size: 9, design: .rounded))
                                        .fontWeight(.semibold)
                                        .foregroundColor(theme.textSecondary)
                                }
                            }

                            // Mini day grid for the month
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                                ForEach(1...daysInMonth(year: year, month: month), id: \.self) { day in
                                    let dayColor = dominantMoodColor(year: year, month: month, day: day)
                                    Circle()
                                        .fill(dayColor ?? (isDark ? Color.white : Color.black).opacity(0.12))
                                        .frame(width: 5, height: 5)
                                }
                            }

                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .frame(height: 92)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill((isDark ? Color.white : Color.black).opacity(isCurrent ? 0.12 : 0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(isCurrent ? theme.accent.opacity(0.6) : Color.clear, lineWidth: 1)
                        )
                    }
                }
            }
        .padding(.bottom, 20)
    }

    private func makeMonthDate(year: Int, month: Int) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        return calendar.date(from: comps) ?? Date()
    }

    private func daysInMonth(year: Int, month: Int) -> Int {
        let date = makeMonthDate(year: year, month: month)
        return calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }

    private func entriesForMonth(year: Int, month: Int) -> [MoodEntry] {
        entries.filter {
            calendar.component(.year, from: $0.date) == year &&
            calendar.component(.month, from: $0.date) == month
        }
    }

    private func dominantMood(year: Int, month: Int, day: Int) -> SpectrumMoodCategory? {
        let dayEntries = entries.filter {
            calendar.component(.year, from: $0.date) == year &&
            calendar.component(.month, from: $0.date) == month &&
            calendar.component(.day, from: $0.date) == day
        }
        return dayEntries.first?.resolvedMood.spectrumCategory
    }

    private func dominantMoodColor(year: Int, month: Int, day: Int) -> Color? {
        let dayEntries = entries.filter {
            calendar.component(.year, from: $0.date) == year &&
            calendar.component(.month, from: $0.date) == month &&
            calendar.component(.day, from: $0.date) == day
        }
        return dayEntries.first?.resolvedMood.displayColor
    }
}

// MARK: - Month & Year Picker Sheet
struct MonthYearPickerSheet: View {
    @Binding var selectedDate: Date
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var pickedMonth: Int = 1
    @State private var pickedYear: Int = 2026

    private var calendar: Calendar { AppLanguage.currentCalendar }
    private var months: [String] { calendar.monthSymbols }
    private var years: [Int] {
        let currentYear = calendar.component(.year, from: Date())
        return Array((currentYear - 75)...(currentYear + 25))
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        ZStack {
            (isDark ? Color.darkTheme.bgDarker : Color.lightTheme.bgLight)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Button("Today") {
                        selectedDate = Date()
                        dismiss()
                    }
                    .font(AppFont.subheadline(design: .rounded))
                    .fontWeight(.semibold)
                    .foregroundColor(theme.accent)

                    Spacer()

                    Text("Select Month & Year")
                        .font(AppFont.headline(design: .rounded))
                        .foregroundColor(theme.textPrimary)

                    Spacer()

                    Button("Done") {
                        var components = DateComponents()
                        components.year = pickedYear
                        components.month = pickedMonth
                        components.day = 1
                        if let newDate = calendar.date(from: components) {
                            selectedDate = newDate
                        }
                        dismiss()
                    }
                    .font(AppFont.subheadline(design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(theme.accent)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                HStack(spacing: 0) {
                    Picker("Month", selection: $pickedMonth) {
                        ForEach(1...12, id: \.self) { month in
                            Text(months[month - 1])
                                .foregroundColor(theme.textPrimary)
                                .tag(month)
                        }
                    }
                    .pickerStyle(.wheel)

                    Picker("Year", selection: $pickedYear) {
                        ForEach(years, id: \.self) { year in
                            Text(AppLanguage.localizedYearString(year))
                                .foregroundColor(theme.textPrimary)
                                .tag(year)
                        }
                    }
                    .pickerStyle(.wheel)
                }
                .frame(height: 200)
                .padding(.horizontal, 12)

                Spacer()
            }
        }
        .onAppear {
            pickedMonth = calendar.component(.month, from: selectedDate)
            pickedYear = calendar.component(.year, from: selectedDate)
        }
    }
}

// MARK: - Enhanced Calendar Day View
struct EnhancedCalendarDayView: View {
    let date: Date
    let isCurrentMonth: Bool
    let entries: [MoodEntry]
    let isToday: Bool
    let isDark: Bool

    private var calendar: Calendar { AppLanguage.currentCalendar }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(spacing: 6) {
            Text("\(calendar.component(.day, from: date))")
                .font(AppFont.font(size: 16, design: .rounded))
                .fontWeight(isToday ? .bold : .medium)
                .foregroundColor(isCurrentMonth ? theme.textPrimary : theme.textSecondary.opacity(0.3))
                .frame(width: 40, height: 40)
                .background(
                    Circle()
                        .fill(isToday ? theme.accent : Color.clear)
                )

            // Mood indicator dots (show multiple if multiple moods)
            HStack(spacing: 2) {
                ForEach(entries.prefix(3)) { entry in
                    Circle()
                        .fill(entry.resolvedMood.displayColor)
                        .frame(width: 6, height: 6)
                }
            }
            .frame(height: 8)
        }
    }
}

// MARK: - Enhanced Date Detail Sheet
struct EnhancedDateDetailSheet: View {
    let date: Date
    let entries: [MoodEntry]
    let isDark: Bool
    let onDelete: (MoodEntry) -> Void
    @Environment(\.dismiss) var dismiss

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        ZStack {
            // Dynamic theme background
            (isDark ? Color.darkTheme.bgDarker : Color.lightTheme.bgLight)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Date Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(formattedDate)
                            .font(AppFont.title2(design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(theme.textPrimary)

                        Text("\(entries.count) \(entries.count == 1 ? "entry" : "entries")")
                            .font(AppFont.subheadline(design: .rounded))
                            .foregroundColor(theme.textSecondary)
                    }

                    Spacer()

                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(theme.textSecondary)
                    }
                }
                .padding(.horizontal, 25)
                .padding(.top, 25)
                .padding(.bottom, 20)

                if entries.isEmpty {
                    VStack(spacing: 15) {
                        Image(systemName: "calendar.badge.exclamationmark")
                            .font(.system(size: 50))
                            .foregroundColor(theme.textSecondary.opacity(0.5))

                        Text("No entries for this day")
                            .font(AppFont.headline())
                            .foregroundColor(theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)

                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 15) {
                            ForEach(entries) { entry in
                                EnhancedEntryCard(entry: entry, isDark: isDark, onDelete: {
                                    onDelete(entry)
                                })
                            }
                        }
                        .padding(.horizontal, 25)
                        .padding(.bottom, 30)
                    }
                }
            }
        }
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.calendar = AppLanguage.currentCalendar
        formatter.locale = AppLanguage.currentLocale
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        return formatter.string(from: date)
    }
}

// MARK: - Enhanced Entry Card
struct EnhancedEntryCard: View {
    let entry: MoodEntry
    let isDark: Bool
    let onDelete: () -> Void
    @EnvironmentObject var dataManager: DataManager
    @State private var showingDeleteAlert = false
    @State private var showingFullEntry = false
    @State private var showingFullPhoto = false
    @State private var audioPlayer: AVAudioPlayer?
    @State private var audioDelegate: AudioPlayerDelegate?
    @State private var isPlayingAudio = false

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        HStack(alignment: .top, spacing: 15) {
            // Time with time-of-day icon
            VStack(spacing: 6) {
                Text(entry.date.timeOfDay.emoji)
                    .font(.system(size: 24))

                Text(entry.formattedTime)
                    .font(AppFont.caption(design: .rounded))
                    .fontWeight(.medium)
                    .foregroundColor(theme.textSecondary)
            }
            .frame(width: 65)

            // Content with colored left border
            VStack(alignment: .leading, spacing: 12) {
                // Mood header
                HStack(spacing: 10) {
                    MoodEmojiView(emoji: entry.displayEmoji, size: 34)

                    Text(entry.resolvedMood.displayName)
                        .font(AppFont.headline(design: .rounded))
                        .foregroundColor(theme.textPrimary)

                    Spacer()

                    Button(action: { showingFullEntry = true }) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption)
                            .foregroundColor(theme.accent)
                            .padding(6)
                            .background(Circle().fill(theme.accent.opacity(0.15)))
                    }

                    Button(action: { showingDeleteAlert = true }) {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundColor(.red.opacity(0.8))
                    }
                }

                // Tags
                if !entry.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(entry.tags) { tag in
                                Text("\(tag.icon) \(tag.name)")
                                    .font(AppFont.caption2(design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(theme.accent.opacity(0.15)))
                            }
                        }
                    }
                }

                // Note text
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(AppFont.subheadline(design: .rounded))
                        .foregroundColor(theme.textSecondary)
                        .lineSpacing(4)
                }

                // Photo / GIF attachment (tap for full-screen)
                if let photoData = entry.resolvedPhotoData {
                    Button(action: { showingFullPhoto = true }) {
                        AnimatedMediaView(data: photoData, contentMode: .fill)
                            .frame(maxWidth: .infinity)
                            .frame(height: 200)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
                            )
                    }
                }

                // Audio attachment
                if entry.hasAudio {
                    HStack(spacing: 12) {
                        Button(action: toggleAudioPlayback) {
                            Image(systemName: isPlayingAudio ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 32))
                                .foregroundColor(theme.accent)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Voice Note")
                                .font(AppFont.subheadline(design: .rounded))
                                .fontWeight(.semibold)
                                .foregroundColor(theme.textPrimary)

                            if let duration = entry.audioDuration {
                                Text(formatDuration(duration))
                                    .font(AppFont.caption(design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                            }
                        }

                        Spacer()

                        Image(systemName: "waveform")
                            .font(.system(size: 20))
                            .foregroundColor(theme.accent.opacity(0.5))
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(theme.accent.opacity(0.2))
                    )
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                HStack(spacing: 0) {
                    // Colored left border
                    Rectangle()
                        .fill(entry.resolvedMood.displayColor)
                        .frame(width: 4)

                    Color.white.opacity(0.08)
                }
            )
            .cornerRadius(12)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            showingFullEntry = true
        }
        .sheet(isPresented: $showingFullEntry) {
            EntryDetailSheet(
                entry: entry,
                isDark: isDark,
                onDelete: {
                    stopAudio()
                    onDelete()
                }
            )
            .environmentObject(dataManager)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingFullPhoto) {
            if let photoData = entry.resolvedPhotoData {
                ZStack {
                    Color.black.ignoresSafeArea()
                    VStack {
                        HStack {
                            Spacer()
                            Button(action: { showingFullPhoto = false }) {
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
        .alert("Delete Entry?", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                stopAudio()
                onDelete()
            }
        } message: {
            Text("This entry will be permanently deleted.")
        }
    }

    // MARK: - Audio Playback

    private func toggleAudioPlayback() {
        if isPlayingAudio {
            stopAudio()
        } else {
            playAudio()
        }
    }

    private func playAudio() {
        guard let audioData = entry.resolvedAudioData else { return }

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let delegate = AudioPlayerDelegate(onFinish: {
                DispatchQueue.main.async {
                    self.isPlayingAudio = false
                    try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                }
            })
            audioDelegate = delegate
            audioPlayer = try AVAudioPlayer(data: audioData)
            audioPlayer?.delegate = delegate
            audioPlayer?.play()
            isPlayingAudio = true
        } catch {
            print("Error playing audio: \(error)")
        }
    }

    private func stopAudio() {
        audioPlayer?.stop()
        audioPlayer = nil
        audioDelegate = nil
        isPlayingAudio = false
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// MARK: - Audio Player Delegate
class AudioPlayerDelegate: NSObject, AVAudioPlayerDelegate {
    let onFinish: () -> Void

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onFinish()
    }
}

// MARK: - Mood Heatmap View
struct MoodHeatmapView: View {
    let currentDate: Date
    let entries: [MoodEntry]
    let isDark: Bool
    let onDateTap: (Date) -> Void

    private var calendar: Calendar { AppLanguage.currentCalendar }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        VStack(spacing: 15) {
            // Info text
            HStack {
                Text("Activity over the last 12 weeks")
                    .font(AppFont.caption(design: .rounded))
                    .foregroundColor(theme.textSecondary)

                Spacer()

                // Legend
                HStack(spacing: 6) {
                    Text("Less")
                        .font(AppFont.caption2(design: .rounded))
                        .foregroundColor(theme.textSecondary)

                    ForEach(0..<5) { intensity in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(heatmapColor(for: intensity))
                            .frame(width: 12, height: 12)
                    }

                    Text("More")
                        .font(AppFont.caption2(design: .rounded))
                        .foregroundColor(theme.textSecondary)
                }
            }

            // Heatmap Grid
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(generateHeatmapDays().enumerated()), id: \.offset) { index, date in
                    HeatmapDayCell(
                        date: date,
                        entries: getEntries(for: date),
                        isDark: isDark
                    )
                    .onTapGesture {
                        onDateTap(date)
                    }
                }
            }
        }
        .padding(.vertical, 10)
    }

    private func generateHeatmapDays() -> [Date] {
        var days: [Date] = []
        let weeksToShow = 12
        let totalDays = weeksToShow * 7

        // Always start from 12 weeks ago from TODAY (not currentDate which is the viewed month)
        let today = Date()
        guard let startDate = calendar.date(byAdding: .day, value: -totalDays, to: today) else {
            return days
        }

        // Generate dates for each day
        for dayOffset in 0..<totalDays {
            if let date = calendar.date(byAdding: .day, value: dayOffset, to: startDate) {
                days.append(date)
            }
        }

        return days
    }

    private func getEntries(for date: Date) -> [MoodEntry] {
        return entries.filter { calendar.isDate($0.date, inSameDayAs: date) }
    }

    private func heatmapColor(for intensity: Int) -> Color {
        // Stack Overflow style legend: purple shades from lightest to darkest
        switch intensity {
        case 0: return (isDark ? Color.white : Color.gray).opacity(0.05)
        case 1: return theme.accent.opacity(0.3)   // Lightest
        case 2: return theme.accent.opacity(0.5)   // Lighter
        case 3: return theme.accent.opacity(0.7)   // Light
        case 4: return theme.accent.opacity(0.85)  // Dark
        default: return theme.accent               // Darkest
        }
    }
}

// MARK: - Heatmap Day Cell
struct HeatmapDayCell: View {
    let date: Date
    let entries: [MoodEntry]
    let isDark: Bool

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(cellColor)
            .frame(height: 35)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke((isDark ? Color.white : Color.gray).opacity(0.1), lineWidth: 0.5)
            )
    }

    private var cellColor: Color {
        let count = entries.count

        // Stack Overflow style: single color (purple) with varying intensity
        guard count > 0 else {
            return (isDark ? Color.white : Color.gray).opacity(0.05)
        }

        // Purple intensity based on number of entries (like Stack Overflow)
        switch count {
        case 1:
            return theme.accent.opacity(0.3)  // Lightest
        case 2:
            return theme.accent.opacity(0.5)  // Lighter
        case 3:
            return theme.accent.opacity(0.7)  // Light
        case 4:
            return theme.accent.opacity(0.85) // Dark
        default:
            return theme.accent               // Darkest (full opacity)
        }
    }
}

#Preview {
    HistoryView()
        .environmentObject(DataManager())
}
