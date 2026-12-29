//
//  MoodReportExportSheet.swift
//  DailyMoodTracker
//
//  Simplified PDF Report configuration sheet with Date Range, Report Type,
//  independent Language selector, Selected Reflections picker, Topics to
//  discuss input, optional password protection, and in-app PDFKit preview.
//

import PDFKit
import SwiftUI

struct MoodReportExportSheet: View {
    let entries: [MoodEntry]
    let isDark: Bool

    @Environment(\.dismiss) private var dismiss
    @AppStorage("userName") private var userName: String = ""
    @ObservedObject private var themeManager = MoodThemeManager.shared

    @State private var startDate: Date
    @State private var endDate: Date
    @State private var selectedPreset: DatePreset?
    @State private var reportMode: MoodReportMode = .summary
    @State private var reportLanguage: AppLanguage = AppLanguage(rawValue: AppLanguage.currentCode) ?? .en
    @State private var includeUserName: Bool = false
    @State private var includeTags: Bool = true
    @State private var includeNotes: Bool = false
    @State private var selectedReflectionIDs: Set<UUID> = []
    @State private var topicsToDiscuss: String = ""
    @State private var protectWithPassword: Bool = false
    @State private var pdfPassword: String = ""
    @State private var isGenerating: Bool = false
    @State private var previewItem: PreviewPDFItem? = nil
    @State private var exportErrorMessage: String? = nil

    enum DatePreset: String, CaseIterable, Identifiable {
        case sevenDays = "7D"
        case thirtyDays = "30D"
        case threeMonths = "3M"
        case oneYear = "1Y"
        case all = "All"

        var id: String { rawValue }

        var label: String {
            switch self {
            case .sevenDays: return L10n.string("7D")
            case .thirtyDays: return L10n.string("30D")
            case .threeMonths: return L10n.string("3M")
            case .oneYear: return L10n.string("1Y")
            case .all: return L10n.string("All")
            }
        }

        init(analyticsRange: AnalyticsDateRange) {
            switch analyticsRange {
            case .sevenDays: self = .sevenDays
            case .thirtyDays: self = .thirtyDays
            case .threeMonths: self = .threeMonths
            case .oneYear: self = .oneYear
            }
        }
    }

    init(entries: [MoodEntry], isDark: Bool, initialPreset: DatePreset = .thirtyDays) {
        self.entries = entries
        self.isDark = isDark
        let cal = AppLanguage.currentCalendar
        let today = cal.startOfDay(for: Date())
        let computedStart: Date
        switch initialPreset {
        case .sevenDays:
            computedStart = cal.date(byAdding: .day, value: -6, to: today) ?? today
        case .thirtyDays:
            computedStart = cal.date(byAdding: .day, value: -29, to: today) ?? today
        case .threeMonths:
            computedStart = cal.date(byAdding: .month, value: -3, to: today) ?? today
        case .oneYear:
            computedStart = cal.date(byAdding: .year, value: -1, to: today) ?? today
        case .all:
            if let earliest = entries.map(\.date).min() {
                computedStart = cal.startOfDay(for: earliest)
            } else {
                computedStart = cal.date(byAdding: .day, value: -29, to: today) ?? today
            }
        }
        _startDate = State(initialValue: computedStart)
        _endDate = State(initialValue: today)
        _selectedPreset = State(initialValue: initialPreset)
    }

    private var theme: ThemeColors {
        isDark ? Color.darkTheme : Color.lightTheme
    }

    private var activeAccent: Color {
        themeManager.activeAccent(isDark: isDark)
    }

    private var maxSelectableDate: Date {
        let cal = AppLanguage.currentCalendar
        return cal.date(bySettingHour: 23, minute: 59, second: 59, of: Date()) ?? Date()
    }

    private var fromDateBinding: Binding<Date> {
        Binding(
            get: { startDate },
            set: { newValue in
                startDate = newValue
                if newValue > endDate {
                    endDate = newValue
                }
                selectedPreset = nil
            }
        )
    }

    private var toDateBinding: Binding<Date> {
        Binding(
            get: { endDate },
            set: { newValue in
                endDate = newValue
                if newValue < startDate {
                    startDate = newValue
                }
                selectedPreset = nil
            }
        )
    }

    private var entriesInRange: [MoodEntry] {
        let cal = AppLanguage.currentCalendar
        let start = cal.startOfDay(for: min(startDate, endDate))
        let endDay = cal.startOfDay(for: max(startDate, endDate))
        let endExcl = cal.date(byAdding: .day, value: 1, to: endDay) ?? endDay
        return entries
            .filter { $0.date >= start && $0.date < endExcl }
            .sorted { $0.date > $1.date }
    }

    private var availableNoteEntries: [MoodEntry] {
        entriesInRange.filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DarkThemeBackground(isDark: isDark)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        // Date Range Card
                        DarkThemeCard(padding: 14, isDark: isDark) {
                            VStack(alignment: .leading, spacing: 12) {
                                cardHeader(
                                    L10n.string("Date Range"),
                                    systemImage: "calendar",
                                    tint: SpectrumMoodCategory.happy.mutedAccentColor
                                )

                                HStack(spacing: 6) {
                                    ForEach(DatePreset.allCases) { preset in
                                        let isSelected = selectedPreset == preset
                                        Button {
                                            applyPreset(preset)
                                        } label: {
                                            Text(preset.label)
                                                .font(AppFont.caption(weight: .semibold, design: .rounded))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 7)
                                                .foregroundColor(isSelected ? activeAccent.accessibleForeground : theme.textPrimary)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 8)
                                                        .fill(isSelected ? activeAccent : (isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                VStack(spacing: 8) {
                                    DatePicker(
                                        L10n.string("From"),
                                        selection: fromDateBinding,
                                        in: ...maxSelectableDate,
                                        displayedComponents: .date
                                    )
                                    .datePickerStyle(.compact)

                                    DatePicker(
                                        L10n.string("To"),
                                        selection: toDateBinding,
                                        in: ...maxSelectableDate,
                                        displayedComponents: .date
                                    )
                                    .datePickerStyle(.compact)
                                }
                                .font(AppFont.subheadline(design: .rounded))
                                .foregroundColor(theme.textPrimary)
                                .tint(activeAccent)
                                .environment(\.locale, AppLanguage.currentLocale)
                                .environment(\.calendar, AppLanguage.currentCalendar)

                                HStack(spacing: 6) {
                                    let count = entriesInRange.count
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption)
                                        .foregroundColor(count > 0 ? activeAccent : theme.textSecondary)
                                    Text(
                                        count == 0
                                            ? L10n.string("No entries in this date range")
                                            : (count == 1
                                                ? L10n.string("1 check-in in range")
                                                : L10n.format("%lld check-ins in range", count))
                                    )
                                    .font(AppFont.caption(design: .rounded))
                                    .foregroundColor(theme.textSecondary)
                                }
                            }
                        }

                        // Independent PDF Language Selector
                        DarkThemeCard(padding: 14, isDark: isDark) {
                            HStack(spacing: 10) {
                                cardHeader(
                                    L10n.string("Report Language"),
                                    systemImage: "globe",
                                    tint: SpectrumMoodCategory.sad.mutedAccentColor
                                )

                                Spacer()

                                HStack(spacing: 4) {
                                    ForEach(AppLanguage.allCases) { lang in
                                        let isSelected = reportLanguage == lang
                                        Button {
                                            reportLanguage = lang
                                        } label: {
                                            Text(lang.shortCode.uppercased())
                                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .foregroundColor(isSelected ? activeAccent.accessibleForeground : theme.textSecondary)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 7)
                                                        .fill(isSelected ? activeAccent : Color.clear)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(3)
                                .background(
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill((isDark ? Color.white : Color.black).opacity(0.08))
                                )
                            }
                        }

                        // Report Type Card
                        DarkThemeCard(padding: 14, isDark: isDark) {
                            VStack(alignment: .leading, spacing: 10) {
                                cardHeader(
                                    L10n.string("Report Format"),
                                    systemImage: "doc.text.magnifyingglass",
                                    tint: SpectrumMoodCategory.calm.mutedAccentColor
                                )

                                ForEach(MoodReportMode.allCases) { mode in
                                    let isSelected = reportMode == mode
                                    Button {
                                        reportMode = mode
                                    } label: {
                                        HStack(alignment: .top, spacing: 12) {
                                            Image(systemName: mode.icon)
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundColor(isSelected ? activeAccent : theme.textSecondary)
                                                .frame(width: 26, height: 26)

                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(mode.title)
                                                    .font(AppFont.subheadline(weight: .semibold, design: .rounded))
                                                    .foregroundColor(theme.textPrimary)
                                                Text(mode.subtitle)
                                                    .font(AppFont.caption(design: .rounded))
                                                    .foregroundColor(theme.textSecondary)
                                                    .multilineTextAlignment(.leading)
                                            }

                                            Spacer(minLength: 4)

                                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                                .foregroundColor(isSelected ? activeAccent : theme.textSecondary.opacity(0.5))
                                        }
                                        .padding(12)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12)
                                                .fill(isSelected ? activeAccent.opacity(0.14) : (isDark ? Color.white.opacity(0.05) : Color.black.opacity(0.035)))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 12)
                                                        .stroke(isSelected ? activeAccent.opacity(0.6) : Color.clear, lineWidth: 1.2)
                                                )
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Privacy & Sections Card
                        DarkThemeCard(padding: 14, isDark: isDark) {
                            VStack(alignment: .leading, spacing: 10) {
                                cardHeader(
                                    L10n.string("Privacy & Sections"),
                                    systemImage: "hand.raised.fill",
                                    tint: SpectrumMoodCategory.anxious.mutedAccentColor
                                )

                                Toggle(L10n.string("Include my name"), isOn: $includeUserName)
                                Toggle(L10n.string("Include activity tags"), isOn: $includeTags)
                                Toggle(L10n.string("Include selected notes"), isOn: $includeNotes)

                                if includeNotes {
                                    selectedReflectionsPicker
                                }

                                Toggle(L10n.string("Protect PDF with password"), isOn: $protectWithPassword)

                                if protectWithPassword {
                                    SecureField(L10n.string("Enter PDF password"), text: $pdfPassword)
                                        .textFieldStyle(.plain)
                                        .font(AppFont.subheadline(design: .rounded))
                                        .foregroundColor(theme.textPrimary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10)
                                                .fill((isDark ? Color.white : Color.black).opacity(0.08))
                                        )
                                }
                            }
                            .font(AppFont.subheadline(design: .rounded))
                            .foregroundColor(theme.textPrimary)
                            .tint(activeAccent)
                        }

                        // Topics to Discuss Card (optional user-written prompts)
                        DarkThemeCard(padding: 14, isDark: isDark) {
                            VStack(alignment: .leading, spacing: 8) {
                                cardHeader(
                                    L10n.string("Topics to discuss"),
                                    systemImage: "text.bubble",
                                    tint: SpectrumMoodCategory.amazing.mutedAccentColor
                                )

                                TextField(
                                    L10n.string("Optional notes or questions for your session..."),
                                    text: $topicsToDiscuss,
                                    axis: .vertical
                                )
                                .lineLimit(3...6)
                                .font(AppFont.subheadline(design: .rounded))
                                .foregroundColor(theme.textPrimary)
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill((isDark ? Color.white : Color.black).opacity(0.07))
                                )
                            }
                        }

                        // Generate & Preview Button
                        Button {
                            generateAndPreview()
                        } label: {
                            HStack(spacing: 8) {
                                if isGenerating {
                                    ProgressView()
                                        .tint(theme.accent.accessibleForeground)
                                } else {
                                    Image(systemName: "doc.richtext.fill")
                                }
                                Text(L10n.string("Preview & Share PDF"))
                                    .font(AppFont.headline(weight: .semibold, design: .rounded))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundColor(activeAccent.accessibleForeground)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(activeAccent)
                            )
                        }
                        .disabled(isGenerating || (protectWithPassword && pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(L10n.string("PDF Mood Report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.string("Done")) { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L10n.string("Done")) {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .sheet(item: $previewItem) { item in
                PDFPreviewSheet(url: item.url, password: item.password)
            }
            .alert(
                L10n.string("Export Failed"),
                isPresented: Binding(
                    get: { exportErrorMessage != nil },
                    set: { if !$0 { exportErrorMessage = nil } }
                )
            ) {
                Button(L10n.string("OK"), role: .cancel) {
                    exportErrorMessage = nil
                }
            } message: {
                Text(exportErrorMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var selectedReflectionsPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.string("Select reflections to include"))
                .font(AppFont.caption(weight: .semibold, design: .rounded))
                .foregroundColor(theme.textSecondary)

            if availableNoteEntries.isEmpty {
                Text(L10n.string("No written notes in this date range"))
                    .font(AppFont.caption(design: .rounded))
                    .foregroundColor(theme.textSecondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 6) {
                    ForEach(availableNoteEntries.prefix(12)) { entry in
                        let isChosen = selectedReflectionIDs.contains(entry.id)
                        Button {
                            if isChosen {
                                selectedReflectionIDs.remove(entry.id)
                            } else {
                                selectedReflectionIDs.insert(entry.id)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(isChosen ? activeAccent : theme.textSecondary.opacity(0.5))
                                Text(entry.resolvedMood.displayEmoji)
                                    .font(.system(size: 14))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.formattedDate)
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(theme.textSecondary)
                                    Text(entry.note)
                                        .font(AppFont.caption(design: .rounded))
                                        .foregroundColor(theme.textPrimary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(isChosen ? activeAccent.opacity(0.14) : (isDark ? Color.white.opacity(0.05) : Color.black.opacity(0.04)))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func cardHeader(_ title: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(tint.opacity(isDark ? 0.22 : 0.16))
                )
            Text(title)
                .font(AppFont.subheadline(weight: .semibold, design: .rounded))
                .foregroundColor(theme.textPrimary)
        }
    }

    private func applyPreset(_ preset: DatePreset) {
        selectedPreset = preset
        let cal = AppLanguage.currentCalendar
        let today = cal.startOfDay(for: Date())
        endDate = today
        switch preset {
        case .sevenDays:
            startDate = cal.date(byAdding: .day, value: -6, to: today) ?? today
        case .thirtyDays:
            startDate = cal.date(byAdding: .day, value: -29, to: today) ?? today
        case .threeMonths:
            startDate = cal.date(byAdding: .month, value: -3, to: today) ?? today
        case .oneYear:
            startDate = cal.date(byAdding: .year, value: -1, to: today) ?? today
        case .all:
            if let earliest = entries.map(\.date).min() {
                startDate = cal.startOfDay(for: earliest)
            } else {
                startDate = cal.date(byAdding: .day, value: -29, to: today) ?? today
            }
        }
    }

    private func generateAndPreview() {
        isGenerating = true
        let pwd = protectWithPassword ? pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        let config = MoodReportConfiguration(
            startDate: startDate,
            endDate: endDate,
            mode: reportMode,
            reportLanguage: reportLanguage,
            includeUserName: includeUserName,
            includeNotes: includeNotes,
            includeTags: includeTags,
            selectedReflectionIDs: selectedReflectionIDs,
            topicsToDiscuss: topicsToDiscuss,
            pdfPassword: pwd,
            userName: userName
        )
        let snapshot = entries
        let isPasswordProtected = !(pwd?.isEmpty ?? true)
        DispatchQueue.global(qos: .userInitiated).async {
            let url = MoodReportPDFGenerator.exportPDFFile(allEntries: snapshot, config: config)
            DispatchQueue.main.async {
                isGenerating = false
                if let url {
                    previewItem = PreviewPDFItem(url: url, password: pwd)
                } else {
                    exportErrorMessage = isPasswordProtected
                        ? L10n.string("Could not protect the PDF with a password. No unencrypted file was created.")
                        : L10n.string("Could not generate the PDF report. Please try again.")
                }
            }
        }
    }
}

private struct PreviewPDFItem: Identifiable {
    let id = UUID()
    let url: URL
    let password: String?
}

private struct PDFPreviewSheet: View {
    let url: URL
    let password: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PDFKitView(url: url, password: password)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(L10n.string("Report Preview"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.string("Close")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        ShareLink(item: url) {
                            Label(L10n.string("Share"), systemImage: "square.and.arrow.up")
                        }
                    }
                }
        }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let url: URL
    let password: String?

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        if let doc = PDFDocument(url: url) {
            if doc.isLocked, let password, !password.isEmpty {
                _ = doc.unlock(withPassword: password)
            }
            view.document = doc
        }
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}
}
