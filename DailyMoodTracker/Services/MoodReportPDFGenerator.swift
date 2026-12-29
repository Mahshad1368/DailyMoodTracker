//
//  MoodReportPDFGenerator.swift
//  DailyMoodTracker
//
//  Generates a calm, print-friendly A4 PDF mood report designed for
//  personal reflection and therapy/counseling sessions, with strict
//  statistical thresholds, RTL support, and fail-closed encryption.
//

import Foundation
import PDFKit
import SwiftUI
import UIKit

enum MoodReportMode: String, CaseIterable, Identifiable {
    case summary
    case detailed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .summary: return L10n.string("Summary Report")
        case .detailed: return L10n.string("Detailed Report")
        }
    }

    var subtitle: String {
        switch self {
        case .summary:
            return L10n.string("1–2 page mood summary, patterns, selected reflections & discussion topics.")
        case .detailed:
            return L10n.string("Summary plus a full chronological appendix of recorded check-ins.")
        }
    }

    var icon: String {
        switch self {
        case .summary: return "doc.richtext"
        case .detailed: return "list.bullet.rectangle.portrait"
        }
    }
}

struct MoodReportConfiguration {
    let startDate: Date
    let endDate: Date
    let mode: MoodReportMode
    let reportLanguage: AppLanguage
    let includeUserName: Bool
    let includeNotes: Bool
    let includeTags: Bool
    let includeSessionNotesSpace: Bool
    let selectedReflectionIDs: Set<UUID>
    let topicsToDiscuss: String
    let pdfPassword: String?
    let userName: String
    let calendar: Calendar
    let locale: Locale

    init(
        startDate: Date,
        endDate: Date,
        mode: MoodReportMode,
        reportLanguage: AppLanguage = AppLanguage(rawValue: AppLanguage.currentCode) ?? .en,
        includeUserName: Bool = false,
        includeNotes: Bool = false,
        includeTags: Bool = true,
        includeSessionNotesSpace: Bool = false,
        selectedReflectionIDs: Set<UUID> = [],
        topicsToDiscuss: String = "",
        pdfPassword: String? = nil,
        userName: String = UserDefaults.standard.string(forKey: "userName") ?? "",
        calendar: Calendar? = nil,
        locale: Locale? = nil
    ) {
        if startDate <= endDate {
            self.startDate = startDate
            self.endDate = endDate
        } else {
            self.startDate = endDate
            self.endDate = startDate
        }
        self.mode = mode
        self.reportLanguage = reportLanguage
        self.includeUserName = includeUserName
        self.includeNotes = includeNotes
        self.includeTags = includeTags
        self.includeSessionNotesSpace = includeSessionNotesSpace
        self.selectedReflectionIDs = selectedReflectionIDs
        self.topicsToDiscuss = topicsToDiscuss
        self.pdfPassword = pdfPassword
        self.userName = userName

        if let calendar {
            self.calendar = calendar
        } else if reportLanguage == .fa {
            var cal = Calendar(identifier: .persian)
            cal.locale = Locale(identifier: "fa_IR")
            cal.firstWeekday = 7
            self.calendar = cal
        } else {
            var cal = Calendar.current
            cal.locale = Locale(identifier: reportLanguage.rawValue)
            self.calendar = cal
        }

        self.locale = locale ?? Locale(identifier: reportLanguage.rawValue)
    }
}

struct MoodReportPeriodShift: Equatable {
    let category: SpectrumMoodCategory
    let previousPercent: Int
    let currentPercent: Int
}

struct MoodReportPeriodComparison: Equatable {
    let previousCheckIns: Int
    let previousDistinctDays: Int
    let shifts: [MoodReportPeriodShift]
}

struct MoodReportTimeBucket: Identifiable {
    let id = UUID()
    let periodLabel: String
    let checkInCount: Int
    let daysLogged: Int
    let totalDaysInBucket: Int
    let segments: [MoodOverTimeSegment]
}

struct MoodReportTimeSlotStat {
    let slot: PatternTimeOfDay
    let count: Int
    let distinctDays: Int
    let hasSufficientData: Bool
    let topCategories: [SpectrumMoodCategory]
    let topPercentage: Int
}

struct MoodReportObservation: Equatable {
    let headline: String
    let detail: String
    let category: SpectrumMoodCategory
    let contextKey: String
}

struct MoodReportStats {
    let rangeStart: Date
    let rangeEnd: Date
    let filteredEntries: [MoodEntry]
    let totalCheckIns: Int
    let distinctDays: Int
    let totalDaysInRange: Int
    let coveragePercent: Int
    let overview: MoodOverviewSummary
    let periodComparison: MoodReportPeriodComparison?
    let timeBuckets: [MoodReportTimeBucket]
    let timeOfDayStats: [MoodReportTimeSlotStat]
    let observations: [MoodReportObservation]
    let selectedReflections: [MoodEntry]

    static func build(from allEntries: [MoodEntry], config: MoodReportConfiguration) -> MoodReportStats {
        AppLanguage.withTemporaryLanguage(config.reportLanguage.rawValue) {
            let cal = config.calendar
            let startDay = cal.startOfDay(for: config.startDate)
            let endDayStart = cal.startOfDay(for: config.endDate)
            let endExclusive = cal.date(byAdding: .day, value: 1, to: endDayStart) ?? config.endDate

            let filtered = allEntries
                .filter { $0.date >= startDay && $0.date < endExclusive }
                .sorted { $0.date < $1.date }

            let entriesByDay = Dictionary(grouping: filtered) { cal.startOfDay(for: $0.date) }
            let distinctDays = entriesByDay.count
            let totalDays = max(1, (cal.dateComponents([.day], from: startDay, to: endExclusive).day ?? 1))
            let coverage = min(100, Int(round((Double(distinctDays) / Double(totalDays)) * 100.0)))

            let overview = MoodOverviewSummary.build(from: filtered, daysLogged: distinctDays)
            let buckets = buildTimeBuckets(
                entries: filtered,
                startDay: startDay,
                endExclusive: endExclusive,
                totalDays: totalDays,
                calendar: cal,
                locale: config.locale
            )

            // Equal-length previous period comparison (requires >= 10 check-ins in >= 5 days for BOTH periods)
            let prevStart = cal.date(byAdding: .day, value: -totalDays, to: startDay) ?? startDay
            let previousEntries = allEntries.filter { $0.date >= prevStart && $0.date < startDay }
            let prevDays = Set(previousEntries.map { cal.startOfDay(for: $0.date) }).count

            let comparison: MoodReportPeriodComparison? = {
                guard filtered.count >= 10,
                      distinctDays >= 5,
                      previousEntries.count >= 10,
                      prevDays >= 5 else {
                    return nil
                }
                let prevOverview = MoodOverviewSummary.build(from: previousEntries, daysLogged: prevDays)
                let curMap = Dictionary(uniqueKeysWithValues: overview.categories.map { ($0.category, $0.percentage) })
                let prevMap = Dictionary(uniqueKeysWithValues: prevOverview.categories.map { ($0.category, $0.percentage) })
                var shifts: [MoodReportPeriodShift] = []
                for cat in SpectrumMoodCategory.allCases {
                    let curPct = curMap[cat] ?? 0
                    let prevPct = prevMap[cat] ?? 0
                    if abs(curPct - prevPct) >= 5 {
                        shifts.append(MoodReportPeriodShift(category: cat, previousPercent: prevPct, currentPercent: curPct))
                    }
                }
                shifts.sort {
                    let d1 = abs($0.currentPercent - $0.previousPercent)
                    let d2 = abs($1.currentPercent - $1.previousPercent)
                    if d1 != d2 { return d1 > d2 }
                    return $0.currentPercent > $1.currentPercent
                }
                guard !shifts.isEmpty else { return nil }
                return MoodReportPeriodComparison(
                    previousCheckIns: previousEntries.count,
                    previousDistinctDays: prevDays,
                    shifts: Array(shifts.prefix(3))
                )
            }()

            // Time of day breakdown (>= 5 check-ins across >= 3 distinct days required)
            let slotStats: [MoodReportTimeSlotStat] = PatternTimeOfDay.allCases.map { slot in
                let slotEntries = filtered.filter { PatternTimeOfDay.from(date: $0.date, calendar: cal) == slot }
                let slotDays = Set(slotEntries.map { cal.startOfDay(for: $0.date) }).count
                let sufficient = slotEntries.count >= 5 && slotDays >= 3
                guard sufficient else {
                    return MoodReportTimeSlotStat(
                        slot: slot,
                        count: slotEntries.count,
                        distinctDays: slotDays,
                        hasSufficientData: false,
                        topCategories: [],
                        topPercentage: 0
                    )
                }
                let grouped = Dictionary(grouping: slotEntries) { $0.resolvedMood.spectrumCategory }
                let maxCount = grouped.values.map(\.count).max() ?? 0
                let tiedCategories = SpectrumMoodCategory.allCases.filter { grouped[$0]?.count == maxCount }
                let pct = Int(round((Double(maxCount) / Double(slotEntries.count)) * 100.0))
                return MoodReportTimeSlotStat(
                    slot: slot,
                    count: slotEntries.count,
                    distinctDays: slotDays,
                    hasSufficientData: true,
                    topCategories: tiedCategories,
                    topPercentage: pct
                )
            }

            // Grounded, non-causal notable observations (max 3 total, max 2 activity, 0 activity if includeTags == false)
            let observations = buildObservations(
                entries: filtered,
                includeTags: config.includeTags,
                calendar: cal
            )

            // Selected reflections (only when includeNotes == true and user selected specific IDs)
            let reflections: [MoodEntry] = {
                guard config.includeNotes, !config.selectedReflectionIDs.isEmpty else { return [] }
                return filtered.filter {
                    config.selectedReflectionIDs.contains($0.id)
                        && !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
            }()

            return MoodReportStats(
                rangeStart: startDay,
                rangeEnd: endDayStart,
                filteredEntries: filtered,
                totalCheckIns: filtered.count,
                distinctDays: distinctDays,
                totalDaysInRange: totalDays,
                coveragePercent: coverage,
                overview: overview,
                periodComparison: comparison,
                timeBuckets: buckets,
                timeOfDayStats: slotStats,
                observations: observations,
                selectedReflections: reflections
            )
        }
    }

    private static func buildObservations(
        entries: [MoodEntry],
        includeTags: Bool,
        calendar: Calendar
    ) -> [MoodReportObservation] {
        guard entries.count >= 10 else { return [] }

        var candidates: [(score: Int, isActivity: Bool, observation: MoodReportObservation)] = []
        var seenKeys: Set<String> = []

        // 1. Time-of-day observations
        for slot in PatternTimeOfDay.allCases {
            let slotEntries = entries.filter { PatternTimeOfDay.from(date: $0.date, calendar: calendar) == slot }
            let slotDays = Set(slotEntries.map { calendar.startOfDay(for: $0.date) }).count
            let otherEntries = entries.filter { PatternTimeOfDay.from(date: $0.date, calendar: calendar) != slot }
            guard slotEntries.count >= 5, slotDays >= 3, otherEntries.count >= 5 else { continue }

            for cat in SpectrumMoodCategory.allCases {
                let inSlot = slotEntries.filter { $0.resolvedMood.spectrumCategory == cat }.count
                let inOther = otherEntries.filter { $0.resolvedMood.spectrumCategory == cat }.count
                guard inSlot >= 3 else { continue }
                let slotPct = Int(round((Double(inSlot) / Double(slotEntries.count)) * 100.0))
                let otherPct = Int(round((Double(inOther) / Double(otherEntries.count)) * 100.0))
                let lift = slotPct - otherPct
                guard lift >= 12 else { continue }

                let key = "\(cat.rawValue)_time_\(slot.rawValue)"
                guard seenKeys.insert(key).inserted else { continue }
                let headline = L10n.format("%1$@ was recorded more frequently in the %2$@.", cat.displayName, slot.lowercaseName)
                let detail = L10n.format(
                    "%1$lld of %2$lld %3$@ check-ins included %4$@, compared with %5$lld of %6$lld check-ins at other times.",
                    inSlot,
                    slotEntries.count,
                    slot.lowercaseName,
                    cat.displayName,
                    inOther,
                    otherEntries.count
                )
                candidates.append((lift, false, MoodReportObservation(
                    headline: headline,
                    detail: detail,
                    category: cat,
                    contextKey: key
                )))
            }
        }

        // 2. Activity observations (strictly disabled when includeTags == false)
        if includeTags {
            for tag in MoodTag.allCases {
                let tagEntries = entries.filter { $0.tags.contains(tag) }
                let tagDays = Set(tagEntries.map { calendar.startOfDay(for: $0.date) }).count
                let otherEntries = entries.filter { !$0.tags.contains(tag) }
                guard tagEntries.count >= 5, tagDays >= 3, otherEntries.count >= 5 else { continue }

                for cat in SpectrumMoodCategory.allCases {
                    let inTag = tagEntries.filter { $0.resolvedMood.spectrumCategory == cat }.count
                    let inOther = otherEntries.filter { $0.resolvedMood.spectrumCategory == cat }.count
                    guard inTag >= 3 else { continue }
                    let tagPct = Int(round((Double(inTag) / Double(tagEntries.count)) * 100.0))
                    let otherPct = Int(round((Double(inOther) / Double(otherEntries.count)) * 100.0))
                    let lift = tagPct - otherPct
                    guard lift >= 12 else { continue }

                    let key = "\(cat.rawValue)_tag_\(tag.rawValue)"
                    guard seenKeys.insert(key).inserted else { continue }
                    let headline = L10n.format("%1$@ was recorded more often alongside %2$@.", cat.displayName, tag.name)
                    let detail = L10n.format(
                        "%1$lld of %2$lld check-ins tagged %3$@ included %4$@, compared with %5$lld of %6$lld other check-ins.",
                        inTag,
                        tagEntries.count,
                        tag.name,
                        cat.displayName,
                        inOther,
                        otherEntries.count
                    )
                    candidates.append((lift, true, MoodReportObservation(
                        headline: headline,
                        detail: detail,
                        category: cat,
                        contextKey: key
                    )))
                }
            }
        }

        candidates.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.observation.contextKey < rhs.observation.contextKey
        }

        var selected: [MoodReportObservation] = []
        var activityCount = 0
        for item in candidates {
            if item.isActivity && activityCount >= 2 { continue }
            selected.append(item.observation)
            if item.isActivity { activityCount += 1 }
            if selected.count >= 3 { break }
        }
        return selected
    }

    private static func buildTimeBuckets(
        entries: [MoodEntry],
        startDay: Date,
        endExclusive: Date,
        totalDays: Int,
        calendar: Calendar,
        locale: Locale
    ) -> [MoodReportTimeBucket] {
        let df = DateFormatter()
        df.calendar = calendar
        df.locale = locale

        let stepUnit: Calendar.Component
        let stepValue: Int
        if totalDays <= 14 {
            stepUnit = .day
            stepValue = 1
            df.setLocalizedDateFormatFromTemplate("Md")
        } else if totalDays <= 45 {
            stepUnit = .day
            stepValue = 7
            df.setLocalizedDateFormatFromTemplate("MMMd")
        } else if totalDays <= 140 {
            stepUnit = .day
            stepValue = 14
            df.setLocalizedDateFormatFromTemplate("MMMd")
        } else {
            stepUnit = .month
            stepValue = 1
            df.setLocalizedDateFormatFromTemplate("MMM")
        }

        var buckets: [MoodReportTimeBucket] = []
        var cursor = startDay
        while cursor < endExclusive {
            let nextRaw = calendar.date(byAdding: stepUnit, value: stepValue, to: cursor) ?? endExclusive
            let next = min(nextRaw, endExclusive)
            let bucketEntries = entries.filter { $0.date >= cursor && $0.date < next }
            let bucketDaysLogged = Set(bucketEntries.map { calendar.startOfDay(for: $0.date) }).count
            let totalBucketDays = max(1, calendar.dateComponents([.day], from: cursor, to: next).day ?? 1)
            let lastIncludedDay = calendar.date(byAdding: .day, value: -1, to: next) ?? cursor

            let label: String
            if totalBucketDays == 1 || calendar.isDate(cursor, inSameDayAs: lastIncludedDay) {
                label = df.string(from: cursor)
            } else {
                label = "\(df.string(from: cursor))–\(df.string(from: lastIncludedDay))"
            }

            buckets.append(MoodReportTimeBucket(
                periodLabel: label,
                checkInCount: bucketEntries.count,
                daysLogged: bucketDaysLogged,
                totalDaysInBucket: totalBucketDays,
                segments: buildSegments(for: bucketEntries)
            ))
            if next <= cursor { break }
            cursor = next
        }
        return buckets
    }

    private static func buildSegments(for entries: [MoodEntry]) -> [MoodOverTimeSegment] {
        guard !entries.isEmpty else { return [] }
        let total = entries.count
        let grouped = Dictionary(grouping: entries) { $0.resolvedMood.spectrumCategory }
        let ordered = SpectrumMoodCategory.allCases.compactMap { cat -> (SpectrumMoodCategory, Int)? in
            guard let count = grouped[cat]?.count, count > 0 else { return nil }
            return (cat, count)
        }

        var floored = ordered.map { Int(floor((Double($0.1) / Double(total)) * 100.0)) }
        var deficit = max(0, 100 - floored.reduce(0, +))
        let remainders = ordered.enumerated().map { idx, item in
            (idx: idx, rem: (Double(item.1) / Double(total)) * 100.0 - Double(floored[idx]), count: item.1)
        }.sorted { lhs, rhs in
            if abs(lhs.rem - rhs.rem) > 1e-9 { return lhs.rem > rhs.rem }
            return lhs.count > rhs.count
        }
        var rIdx = 0
        while deficit > 0 && !remainders.isEmpty {
            floored[remainders[rIdx % remainders.count].idx] += 1
            deficit -= 1
            rIdx += 1
        }

        var cursorPct = 0.0
        return ordered.enumerated().map { idx, item in
            let pct = floored[idx]
            let start = cursorPct
            let end = min(100.0, start + Double(pct))
            cursorPct = end
            return MoodOverTimeSegment(
                category: item.0,
                count: item.1,
                percentage: pct,
                startPercent: start,
                endPercent: end
            )
        }
    }
}

// MARK: - Print-Friendly Editorial A4 PDF Renderer
enum MoodReportPDFGenerator {
    private static let pageWidth: CGFloat = 595.2
    private static let pageHeight: CGFloat = 841.8
    private static let margin: CGFloat = 42.0
    private static let contentWidth: CGFloat = pageWidth - margin * 2
    private static let footerReserve: CGFloat = 42.0
    private static let maxY: CGFloat = pageHeight - footerReserve

    private static let inkPrimary = UIColor(red: 0.13, green: 0.15, blue: 0.14, alpha: 1.0)
    private static let inkSecondary = UIColor(red: 0.36, green: 0.39, blue: 0.37, alpha: 1.0)
    private static let ruleStroke = UIColor(red: 0.85, green: 0.86, blue: 0.84, alpha: 1.0)
    private static let softFill = UIColor(red: 0.96, green: 0.965, blue: 0.955, alpha: 1.0)
    private static let accentOlive = UIColor(red: 0.30, green: 0.39, blue: 0.33, alpha: 1.0)

    static func generatePDF(allEntries: [MoodEntry], config: MoodReportConfiguration) -> Data {
        AppLanguage.withTemporaryLanguage(config.reportLanguage.rawValue) {
            let stats = MoodReportStats.build(from: allEntries, config: config)
            let isRTL = config.reportLanguage == .fa
            let bounds = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
            let renderer = UIGraphicsPDFRenderer(bounds: bounds)

            let dateFmt = DateFormatter()
            dateFmt.calendar = config.calendar
            dateFmt.locale = config.locale
            dateFmt.dateStyle = .medium
            dateFmt.timeStyle = .none
            let periodText = "\(dateFmt.string(from: stats.rangeStart)) – \(dateFmt.string(from: stats.rangeEnd))"
            let generatedText = dateFmt.string(from: Date())

            return renderer.pdfData { ctx in
                var pageNumber = 0
                var pageHasContent = false
                var y: CGFloat = margin

                func startNewPage() {
                    if pageNumber > 0 && !pageHasContent {
                        return
                    }
                    ctx.beginPage()
                    pageNumber += 1
                    pageHasContent = false
                    drawFooter(page: pageNumber, generatedText: generatedText, isRTL: isRTL)
                    if pageNumber > 1 {
                        drawRunningHeader(periodText: periodText, isRTL: isRTL)
                        y = margin + 24
                    } else {
                        y = margin
                    }
                }

                func ensureSpace(_ needed: CGFloat) {
                    if y + needed > maxY {
                        startNewPage()
                    }
                }

                // MARK: Page 1 — Mood Summary
                startNewPage()

                y = drawSummaryHeader(
                    at: y,
                    config: config,
                    stats: stats,
                    periodText: periodText,
                    isRTL: isRTL
                )
                pageHasContent = true
                y += 12

                if stats.totalCheckIns == 0 {
                    y = drawParagraph(
                        L10n.string("No mood entries were recorded during this selected period."),
                        at: y,
                        font: UIFont.systemFont(ofSize: 11.5, weight: .regular),
                        color: inkSecondary,
                        isRTL: isRTL
                    )
                    y += 16
                    let trimmedTopics = config.topicsToDiscuss.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedTopics.isEmpty {
                        y = drawTopicsSection(
                            at: y,
                            topics: trimmedTopics,
                            isRTL: isRTL,
                            ensureSpace: ensureSpace,
                            currentY: { y },
                            setY: { y = $0; pageHasContent = true }
                        )
                    }
                    ensureSpace(24)
                    drawDisclaimer(at: max(y + 8, maxY - 22), isRTL: isRTL)
                    return
                }

                // 1.1 Mood distribution
                y = drawMoodDistributionSection(at: y, stats: stats, isRTL: isRTL)
                pageHasContent = true
                y += 14

                // 1.2 Changes since the previous period (only when both periods have >= 10 check-ins across >= 5 days)
                if let comparison = stats.periodComparison {
                    ensureSpace(105)
                    y = drawPeriodChangesSection(at: y, comparison: comparison, isRTL: isRTL)
                    pageHasContent = true
                    y += 14
                }

                // 1.3 Mood over time (100% stacked bars + period breakdown with No data preserved)
                ensureSpace(140)
                y = drawMoodOverTimeSection(
                    at: y,
                    stats: stats,
                    isRTL: isRTL,
                    ensureSpace: ensureSpace,
                    currentY: { y },
                    setY: { y = $0; pageHasContent = true }
                )
                pageHasContent = true

                // MARK: Page 2 — Patterns & Context
                startNewPage()

                y = drawSectionBanner(L10n.string("Patterns & Context"), at: y, isRTL: isRTL)
                pageHasContent = true
                y += 12

                // 01 · Time of day
                ensureSpace(135)
                y = drawTimeOfDaySection(at: y, stats: stats, isRTL: isRTL)
                pageHasContent = true
                y += 16

                // 02 · Notable observations (max 3 factual observations)
                ensureSpace(70)
                y = drawObservationsSection(at: y, observations: stats.observations, isRTL: isRTL)
                pageHasContent = true
                y += 14

                // 03 · Selected reflections (only when user opted in and selected entries)
                if !stats.selectedReflections.isEmpty {
                    ensureSpace(64)
                    y = drawSelectedReflectionsSection(
                        at: y,
                        reflections: stats.selectedReflections,
                        config: config,
                        isRTL: isRTL,
                        ensureSpace: ensureSpace,
                        currentY: { y },
                        setY: { y = $0; pageHasContent = true }
                    )
                    y += 12
                }

                // 04 · Topics I'd like to discuss (only when user wrote topics)
                let trimmedTopics = config.topicsToDiscuss.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedTopics.isEmpty {
                    ensureSpace(64)
                    y = drawTopicsSection(
                        at: y,
                        topics: trimmedTopics,
                        isRTL: isRTL,
                        ensureSpace: ensureSpace,
                        currentY: { y },
                        setY: { y = $0; pageHasContent = true }
                    )
                    y += 12
                }

                ensureSpace(26)
                drawDisclaimer(at: max(y + 4, maxY - 20), isRTL: isRTL)
                pageHasContent = true

                // MARK: Appendix (Detailed Report)
                if config.mode == .detailed {
                    startNewPage()
                    y = drawDetailedAppendix(
                        at: y,
                        entries: stats.filteredEntries.reversed(),
                        config: config,
                        isRTL: isRTL,
                        ensureSpace: ensureSpace,
                        currentY: { y },
                        setY: { y = $0; pageHasContent = true }
                    )
                }
            }
        }
    }

    static func exportPDFFile(allEntries: [MoodEntry], config: MoodReportConfiguration) -> URL? {
        let data = generatePDF(allEntries: allEntries, config: config)
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        let startStr = fmt.string(from: config.startDate)
        let endStr = fmt.string(from: config.endDate)
        let suffix = config.mode == .summary ? "Summary" : "Detailed"
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("MoodFlex_\(suffix)_\(startStr)_to_\(endStr).pdf")

        if let password = config.pdfPassword?.trimmingCharacters(in: .whitespacesAndNewlines),
           !password.isEmpty {
            guard let pdfDoc = PDFDocument(data: data) else {
                print("❌ Failed to initialize PDFDocument for password protection")
                return nil
            }
            let options: [PDFDocumentWriteOption: Any] = [
                .userPasswordOption: password,
                .ownerPasswordOption: password
            ]
            if pdfDoc.write(to: fileURL, withOptions: options) {
                return fileURL
            }
            try? FileManager.default.removeItem(at: fileURL)
            print("❌ Failed to write password-protected PDF file")
            return nil
        }

        do {
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            print("❌ Failed to write PDF file: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Paragraph Helpers

    private static func paragraphStyle(isRTL: Bool, lineSpacing: CGFloat = 2.5) -> NSMutableParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.baseWritingDirection = isRTL ? .rightToLeft : .leftToRight
        p.alignment = isRTL ? .right : .left
        p.lineSpacing = lineSpacing
        return p
    }

    private static func drawText(
        _ string: String,
        in rect: CGRect,
        font: UIFont,
        color: UIColor,
        alignment: NSTextAlignment? = nil,
        isRTL: Bool = false
    ) {
        let p = paragraphStyle(isRTL: isRTL, lineSpacing: 2.0)
        if let alignment { p.alignment = alignment }
        let attr = NSAttributedString(string: string, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: p
        ])
        attr.draw(in: rect)
    }

    private static func drawParagraph(
        _ string: String,
        at y: CGFloat,
        font: UIFont,
        color: UIColor,
        isRTL: Bool
    ) -> CGFloat {
        let attr = NSAttributedString(string: string, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraphStyle(isRTL: isRTL)
        ])
        let bounding = attr.boundingRect(
            with: CGSize(width: contentWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let h = ceil(bounding.height) + 2
        attr.draw(with: CGRect(x: margin, y: y, width: contentWidth, height: h), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return y + h
    }

    private static func drawHorizontalRule(at y: CGFloat) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: margin, y: y))
        path.addLine(to: CGPoint(x: margin + contentWidth, y: y))
        ruleStroke.setStroke()
        path.lineWidth = 0.75
        path.stroke()
    }

    // MARK: - Headers & Footers

    private static func drawSummaryHeader(
        at startY: CGFloat,
        config: MoodReportConfiguration,
        stats: MoodReportStats,
        periodText: String,
        isRTL: Bool
    ) -> CGFloat {
        var y = startY
        drawText(
            "MOODFLEX",
            in: CGRect(x: margin, y: y, width: contentWidth, height: 15),
            font: UIFont.systemFont(ofSize: 10.5, weight: .semibold),
            color: accentOlive,
            isRTL: isRTL
        )
        y += 16

        drawText(
            L10n.string("Mood Summary"),
            in: CGRect(x: margin, y: y, width: contentWidth, height: 28),
            font: UIFont.systemFont(ofSize: 22, weight: .bold),
            color: inkPrimary,
            isRTL: isRTL
        )
        y += 28

        let trimmedName = config.userName.trimmingCharacters(in: .whitespacesAndNewlines)
        let metaLine: String
        if config.includeUserName && !trimmedName.isEmpty && trimmedName != "User" {
            metaLine = "\(trimmedName)  ·  \(periodText)"
        } else {
            metaLine = periodText
        }
        drawText(
            metaLine,
            in: CGRect(x: margin, y: y, width: contentWidth, height: 18),
            font: UIFont.systemFont(ofSize: 11.5, weight: .medium),
            color: inkSecondary,
            isRTL: isRTL
        )
        y += 18

        let coverageLine = L10n.format(
            "%1$lld check-ins · %2$lld of %3$lld days logged · %4$lld%% coverage",
            stats.totalCheckIns,
            stats.distinctDays,
            stats.totalDaysInRange,
            stats.coveragePercent
        )
        drawText(
            coverageLine,
            in: CGRect(x: margin, y: y, width: contentWidth, height: 18),
            font: UIFont.systemFont(ofSize: 11, weight: .regular),
            color: inkSecondary,
            isRTL: isRTL
        )
        y += 22
        drawMoodSpectrumRibbon(at: y)
        return y + 6
    }

    private static func drawMoodSpectrumRibbon(at y: CGFloat) {
        let categories = SpectrumMoodCategory.allCases
        let segW = contentWidth / CGFloat(categories.count)
        for (idx, cat) in categories.enumerated() {
            let rect = CGRect(x: margin + CGFloat(idx) * segW, y: y, width: segW, height: 3.0)
            UIColor(cat.mutedAccentColor).setFill()
            UIBezierPath(rect: rect).fill()
        }
    }

    private static func drawSectionBanner(_ title: String, at y: CGFloat, isRTL: Bool) -> CGFloat {
        drawText(
            title,
            in: CGRect(x: margin, y: y, width: contentWidth, height: 24),
            font: UIFont.systemFont(ofSize: 18, weight: .bold),
            color: inkPrimary,
            isRTL: isRTL
        )
        drawMoodSpectrumRibbon(at: y + 25)
        return y + 31
    }

    private static func drawSubheading(_ title: String, at y: CGFloat, isRTL: Bool, accentColor: UIColor? = nil) -> CGFloat {
        if let accentColor {
            let pillX = isRTL ? (margin + contentWidth - 3) : margin
            let pillRect = CGRect(x: pillX, y: y + 2, width: 3, height: 13)
            accentColor.setFill()
            UIBezierPath(roundedRect: pillRect, cornerRadius: 1.5).fill()
        }
        let textX = (accentColor != nil && !isRTL) ? margin + 9 : margin
        let textW = accentColor != nil ? contentWidth - 9 : contentWidth
        drawText(
            title,
            in: CGRect(x: textX, y: y, width: textW, height: 19),
            font: UIFont.systemFont(ofSize: 13, weight: .semibold),
            color: inkPrimary,
            isRTL: isRTL
        )
        return y + 21
    }

    private static func drawRunningHeader(periodText: String, isRTL: Bool) {
        drawText(
            "MOODFLEX  ·  \(periodText)",
            in: CGRect(x: margin, y: 18, width: contentWidth, height: 16),
            font: UIFont.systemFont(ofSize: 10, weight: .medium),
            color: inkSecondary,
            isRTL: isRTL
        )
        drawHorizontalRule(at: 36)
    }

    private static func drawFooter(page: Int, generatedText: String, isRTL: Bool) {
        let footerY = pageHeight - 28
        drawHorizontalRule(at: footerY - 6)
        let leftText = L10n.format("Generated on %@", generatedText)
        let rightText = L10n.format("Page %lld", page)
        drawText(
            leftText,
            in: CGRect(x: margin, y: footerY, width: contentWidth * 0.7, height: 16),
            font: UIFont.systemFont(ofSize: 9.5, weight: .regular),
            color: inkSecondary,
            alignment: isRTL ? .right : .left,
            isRTL: isRTL
        )
        drawText(
            rightText,
            in: CGRect(x: margin + contentWidth * 0.7, y: footerY, width: contentWidth * 0.3, height: 16),
            font: UIFont.systemFont(ofSize: 9.5, weight: .medium),
            color: inkSecondary,
            alignment: isRTL ? .left : .right,
            isRTL: isRTL
        )
    }

    private static func drawDisclaimer(at y: CGFloat, isRTL: Bool) {
        drawText(
            L10n.string("This summary reflects self-reported mood entries and is not a clinical diagnosis."),
            in: CGRect(x: margin, y: y, width: contentWidth, height: 18),
            font: UIFont.systemFont(ofSize: 10, weight: .regular),
            color: inkSecondary,
            isRTL: isRTL
        )
    }

    // MARK: - Page 1 Sections

    private static func drawMoodDistributionSection(at startY: CGFloat, stats: MoodReportStats, isRTL: Bool) -> CGFloat {
        var y = drawSubheading(
            L10n.string("Mood distribution"),
            at: startY,
            isRTL: isRTL,
            accentColor: UIColor(SpectrumMoodCategory.happy.mutedAccentColor)
        )

        // Column headers
        let colMoodX = margin
        let colBarX = margin + 150
        let colBarW: CGFloat = 210
        let colCountX = colBarX + colBarW + 14
        let colShareX = margin + contentWidth - 58

        let headerFont = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        drawText(L10n.string("Mood"), in: CGRect(x: colMoodX, y: y, width: 145, height: 16), font: headerFont, color: inkSecondary, alignment: .left)
        drawText(L10n.string("Distribution"), in: CGRect(x: colBarX, y: y, width: colBarW, height: 16), font: headerFont, color: inkSecondary, alignment: .left)
        drawText(L10n.string("Entries"), in: CGRect(x: colCountX, y: y, width: 65, height: 16), font: headerFont, color: inkSecondary, alignment: .right)
        drawText(L10n.string("Share"), in: CGRect(x: colShareX, y: y, width: 58, height: 16), font: headerFont, color: inkSecondary, alignment: .right)
        y += 18
        drawHorizontalRule(at: y)
        y += 6

        let rowFont = UIFont.systemFont(ofSize: 11, weight: .medium)
        let numFont = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let pctFont = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)

        var customNotes: [String] = []
        for stat in stats.overview.categories {
            let label = "\(stat.category.emoji) \(stat.category.displayName)"
            drawText(label, in: CGRect(x: colMoodX, y: y, width: 145, height: 18), font: rowFont, color: inkPrimary, alignment: .left)

            let trackRect = CGRect(x: colBarX, y: y + 4, width: colBarW, height: 9)
            let trackPath = UIBezierPath(roundedRect: trackRect, cornerRadius: 4.5)
            softFill.setFill()
            trackPath.fill()

            let fillW = max(4, colBarW * CGFloat(stat.percentage) / 100.0)
            let fillRect = CGRect(x: colBarX, y: y + 4, width: fillW, height: 9)
            let fillPath = UIBezierPath(roundedRect: fillRect, cornerRadius: 4.5)
            UIColor(stat.category.mutedAccentColor).setFill()
            fillPath.fill()

            drawText("\(stat.count)", in: CGRect(x: colCountX, y: y, width: 65, height: 18), font: numFont, color: inkSecondary, alignment: .right)
            drawText("\(stat.percentage)%", in: CGRect(x: colShareX, y: y, width: 58, height: 18), font: pctFont, color: inkPrimary, alignment: .right)

            let customContributors = stat.contributors.filter { $0.emoji != stat.category.emoji || $0.name != stat.category.displayName }
            if !customContributors.isEmpty {
                let parts = customContributors.map { "\($0.emoji) \($0.name) (\($0.count))" }.joined(separator: ", ")
                customNotes.append("\(stat.category.displayName): \(parts)")
            }

            y += 20
        }

        if !customNotes.isEmpty {
            y += 2
            y = drawParagraph(
                customNotes.joined(separator: "  ·  "),
                at: y,
                font: UIFont.systemFont(ofSize: 10.5, weight: .regular),
                color: inkSecondary,
                isRTL: isRTL
            )
        }

        y += 4
        y = drawParagraph(
            L10n.string("Percentages reflect recorded check-ins, not time spent in each mood."),
            at: y,
            font: UIFont.systemFont(ofSize: 10.5, weight: .regular),
            color: inkSecondary,
            isRTL: isRTL
        )
        return y
    }

    private static func drawPeriodChangesSection(
        at startY: CGFloat,
        comparison: MoodReportPeriodComparison,
        isRTL: Bool
    ) -> CGFloat {
        var y = drawSubheading(
            L10n.string("Changes since the previous period"),
            at: startY,
            isRTL: isRTL,
            accentColor: UIColor(SpectrumMoodCategory.amazing.mutedAccentColor)
        )

        let colMoodX = margin
        let colPrevX = margin + 270
        let colCurX = margin + contentWidth - 85

        let headerFont = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        drawText(L10n.string("Mood"), in: CGRect(x: colMoodX, y: y, width: 240, height: 16), font: headerFont, color: inkSecondary, alignment: .left)
        drawText(L10n.string("Previous"), in: CGRect(x: colPrevX, y: y, width: 85, height: 16), font: headerFont, color: inkSecondary, alignment: .right)
        drawText(L10n.string("Current"), in: CGRect(x: colCurX, y: y, width: 85, height: 16), font: headerFont, color: inkSecondary, alignment: .right)
        y += 18
        drawHorizontalRule(at: y)
        y += 6

        let rowFont = UIFont.systemFont(ofSize: 11, weight: .medium)
        let prevFont = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let curFont = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)

        for shift in comparison.shifts {
            drawText("\(shift.category.emoji) \(shift.category.displayName)", in: CGRect(x: colMoodX, y: y, width: 240, height: 18), font: rowFont, color: inkPrimary, alignment: .left)
            drawText("\(shift.previousPercent)%", in: CGRect(x: colPrevX, y: y, width: 85, height: 18), font: prevFont, color: inkSecondary, alignment: .right)
            drawText("\(shift.currentPercent)%", in: CGRect(x: colCurX, y: y, width: 85, height: 18), font: curFont, color: inkPrimary, alignment: .right)
            y += 18
        }

        y += 2
        let prevSummary = L10n.format(
            "Previous period · %1$lld check-ins across %2$lld days",
            comparison.previousCheckIns,
            comparison.previousDistinctDays
        )
        y = drawParagraph(
            prevSummary,
            at: y,
            font: UIFont.systemFont(ofSize: 10.5, weight: .regular),
            color: inkSecondary,
            isRTL: isRTL
        )
        return y
    }

    private static func drawMoodOverTimeSection(
        at startY: CGFloat,
        stats: MoodReportStats,
        isRTL: Bool,
        ensureSpace: (CGFloat) -> Void,
        currentY: () -> CGFloat,
        setY: (CGFloat) -> Void
    ) -> CGFloat {
        var y = drawSubheading(
            L10n.string("Mood over time"),
            at: startY,
            isRTL: isRTL,
            accentColor: UIColor(SpectrumMoodCategory.calm.mutedAccentColor)
        )

        // 100% Stacked Bar Chart
        let chartH: CGFloat = 74
        let chartLeft = margin + 32
        let chartWidth = contentWidth - 36
        let chartTop = y + 4

        let gridFont = UIFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        for (pct, frac) in [(100, CGFloat(0.0)), (50, CGFloat(0.5)), (0, CGFloat(1.0))] {
            let lineY = chartTop + chartH * frac
            drawText("\(pct)%", in: CGRect(x: margin, y: lineY - 7, width: 28, height: 14), font: gridFont, color: inkSecondary, alignment: .right)
            let p = UIBezierPath()
            p.move(to: CGPoint(x: chartLeft, y: lineY))
            p.addLine(to: CGPoint(x: chartLeft + chartWidth, y: lineY))
            ruleStroke.setStroke()
            p.lineWidth = 0.5
            p.stroke()
        }

        let buckets = stats.timeBuckets
        if !buckets.isEmpty {
            let slotW = chartWidth / CGFloat(buckets.count)
            let barW = min(28, max(5, slotW * 0.62))
            for (idx, bucket) in buckets.enumerated() {
                let x = chartLeft + CGFloat(idx) * slotW + (slotW - barW) / 2.0
                if bucket.segments.isEmpty {
                    // Explicit empty slot outline for "No data"
                    let emptyRect = CGRect(x: x, y: chartTop + chartH - 6, width: barW, height: 6)
                    let emptyPath = UIBezierPath(roundedRect: emptyRect, cornerRadius: 1.5)
                    ruleStroke.setStroke()
                    emptyPath.lineWidth = 0.75
                    emptyPath.stroke()
                } else {
                    for seg in bucket.segments {
                        let yBottom = chartTop + chartH * (1.0 - CGFloat(seg.startPercent) / 100.0)
                        let yTop = chartTop + chartH * (1.0 - CGFloat(seg.endPercent) / 100.0)
                        let segH = max(1.5, yBottom - yTop)
                        let rect = CGRect(x: x, y: yTop, width: barW, height: segH)
                        UIColor(seg.category.mutedAccentColor).setFill()
                        UIBezierPath(rect: rect).fill()
                    }
                }
            }
        }
        y = chartTop + chartH + 10
        setY(y)

        // Period breakdown table (preserving No data rows)
        let colPeriodX = margin
        let colCountX = margin + 270
        let colDaysX = margin + contentWidth - 110

        let headerFont = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        drawText(L10n.string("Period"), in: CGRect(x: colPeriodX, y: y, width: 250, height: 16), font: headerFont, color: inkSecondary, alignment: .left)
        drawText(L10n.string("Check-ins"), in: CGRect(x: colCountX, y: y, width: 85, height: 16), font: headerFont, color: inkSecondary, alignment: .right)
        drawText(L10n.string("Days logged"), in: CGRect(x: colDaysX, y: y, width: 110, height: 16), font: headerFont, color: inkSecondary, alignment: .right)
        y += 18
        drawHorizontalRule(at: y)
        y += 6

        let rowFont = UIFont.systemFont(ofSize: 11, weight: .regular)
        let numFont = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        for bucket in buckets {
            setY(y)
            ensureSpace(20)
            y = currentY()
            drawText(bucket.periodLabel, in: CGRect(x: colPeriodX, y: y, width: 250, height: 18), font: rowFont, color: inkPrimary, alignment: .left)
            if bucket.checkInCount == 0 {
                drawText(L10n.string("No data"), in: CGRect(x: colCountX, y: y, width: 85, height: 18), font: rowFont, color: inkSecondary, alignment: .right)
                drawText("0/\(bucket.totalDaysInBucket)", in: CGRect(x: colDaysX, y: y, width: 110, height: 18), font: numFont, color: inkSecondary, alignment: .right)
            } else {
                drawText("\(bucket.checkInCount)", in: CGRect(x: colCountX, y: y, width: 85, height: 18), font: numFont, color: inkPrimary, alignment: .right)
                drawText("\(bucket.daysLogged)/\(bucket.totalDaysInBucket)", in: CGRect(x: colDaysX, y: y, width: 110, height: 18), font: numFont, color: inkSecondary, alignment: .right)
            }
            y += 18
            setY(y)
        }

        return y
    }

    // MARK: - Page 2 Sections (Patterns & Context)

    private static func drawTimeOfDaySection(at startY: CGFloat, stats: MoodReportStats, isRTL: Bool) -> CGFloat {
        var y = drawSubheading(
            L10n.string("01 · Time of day"),
            at: startY,
            isRTL: isRTL,
            accentColor: UIColor(SpectrumMoodCategory.sad.mutedAccentColor)
        )

        let colTimeX = margin
        let colCountX = margin + 170
        let colMoodX = margin + 275
        let colMoodW = contentWidth - 275

        let headerFont = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        drawText(L10n.string("Time"), in: CGRect(x: colTimeX, y: y, width: 160, height: 16), font: headerFont, color: inkSecondary, alignment: .left)
        drawText(L10n.string("Check-ins"), in: CGRect(x: colCountX, y: y, width: 80, height: 16), font: headerFont, color: inkSecondary, alignment: .right)
        drawText(L10n.string("Most recorded moods"), in: CGRect(x: colMoodX, y: y, width: colMoodW, height: 16), font: headerFont, color: inkSecondary, alignment: .left)
        y += 18
        drawHorizontalRule(at: y)
        y += 6

        let rowFont = UIFont.systemFont(ofSize: 11, weight: .medium)
        let numFont = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)

        for stat in stats.timeOfDayStats {
            drawText(stat.slot.displayName, in: CGRect(x: colTimeX, y: y, width: 160, height: 18), font: rowFont, color: inkPrimary, alignment: .left)
            drawText("\(stat.count)", in: CGRect(x: colCountX, y: y, width: 80, height: 18), font: numFont, color: inkSecondary, alignment: .right)

            let moodLabel: String
            let moodColor: UIColor
            if !stat.hasSufficientData || stat.topCategories.isEmpty {
                moodLabel = L10n.string("Insufficient data")
                moodColor = inkSecondary
            } else {
                let names = stat.topCategories.map(\.displayName).joined(separator: " / ")
                moodLabel = "\(names) \(stat.topPercentage)%"
                moodColor = inkPrimary
            }
            drawText(moodLabel, in: CGRect(x: colMoodX, y: y, width: colMoodW, height: 18), font: rowFont, color: moodColor, alignment: .left)
            y += 21
        }
        return y
    }

    private static func drawObservationsSection(at startY: CGFloat, observations: [MoodReportObservation], isRTL: Bool) -> CGFloat {
        var y = drawSubheading(
            L10n.string("02 · Notable observations"),
            at: startY,
            isRTL: isRTL,
            accentColor: UIColor(SpectrumMoodCategory.anxious.mutedAccentColor)
        )

        if observations.isEmpty {
            y = drawParagraph(
                L10n.string("Not enough repeated patterns in this period yet."),
                at: y,
                font: UIFont.systemFont(ofSize: 11, weight: .regular),
                color: inkSecondary,
                isRTL: isRTL
            )
            return y
        }

        for obs in observations {
            y = drawParagraph(
                "•  \(obs.headline)",
                at: y,
                font: UIFont.systemFont(ofSize: 11, weight: .semibold),
                color: inkPrimary,
                isRTL: isRTL
            )
            y += 2
            y = drawParagraph(
                obs.detail,
                at: y,
                font: UIFont.systemFont(ofSize: 11, weight: .regular),
                color: inkSecondary,
                isRTL: isRTL
            )
            y += 8
        }
        return y
    }

    private static func drawSelectedReflectionsSection(
        at startY: CGFloat,
        reflections: [MoodEntry],
        config: MoodReportConfiguration,
        isRTL: Bool,
        ensureSpace: (CGFloat) -> Void,
        currentY: () -> CGFloat,
        setY: (CGFloat) -> Void
    ) -> CGFloat {
        var y = drawSubheading(
            L10n.string("03 · Selected reflections"),
            at: startY,
            isRTL: isRTL,
            accentColor: UIColor(SpectrumMoodCategory.happy.mutedAccentColor)
        )
        setY(y)

        let dateFmt = DateFormatter()
        dateFmt.calendar = config.calendar
        dateFmt.locale = config.locale
        dateFmt.dateStyle = .medium
        dateFmt.timeStyle = .short

        for entry in reflections {
            let resolved = entry.resolvedMood
            let meta = "\(dateFmt.string(from: entry.date))  ·  \(resolved.displayEmoji) \(resolved.displayName)"
            let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let bodyAttr = NSAttributedString(string: note, attributes: [
                .font: UIFont.systemFont(ofSize: 11, weight: .regular),
                .foregroundColor: inkPrimary,
                .paragraphStyle: paragraphStyle(isRTL: isRTL)
            ])
            let bodyH = ceil(bodyAttr.boundingRect(
                with: CGSize(width: contentWidth, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height)

            ensureSpace(min(bodyH + 26, 90))
            y = currentY()
            drawText(
                meta,
                in: CGRect(x: margin, y: y, width: contentWidth, height: 16),
                font: UIFont.systemFont(ofSize: 11, weight: .semibold),
                color: inkSecondary,
                isRTL: isRTL
            )
            y += 18
            y = drawWrappedParagraphMultiPage(
                note,
                at: y,
                font: UIFont.systemFont(ofSize: 11, weight: .regular),
                color: inkPrimary,
                isRTL: isRTL,
                ensureSpace: ensureSpace,
                currentY: currentY,
                setY: setY
            )
            y += 8
            setY(y)
        }
        return y
    }

    private static func drawTopicsSection(
        at startY: CGFloat,
        topics: String,
        isRTL: Bool,
        ensureSpace: (CGFloat) -> Void,
        currentY: () -> CGFloat,
        setY: (CGFloat) -> Void
    ) -> CGFloat {
        var y = drawSubheading(
            L10n.string("04 · Topics I'd like to discuss"),
            at: startY,
            isRTL: isRTL,
            accentColor: UIColor(SpectrumMoodCategory.amazing.mutedAccentColor)
        )
        setY(y)
        y = drawWrappedParagraphMultiPage(
            topics,
            at: y,
            font: UIFont.systemFont(ofSize: 11, weight: .regular),
            color: inkPrimary,
            isRTL: isRTL,
            ensureSpace: ensureSpace,
            currentY: currentY,
            setY: setY
        )
        return y
    }

    private static func drawWrappedParagraphMultiPage(
        _ text: String,
        at startY: CGFloat,
        font: UIFont,
        color: UIColor,
        isRTL: Bool,
        ensureSpace: (CGFloat) -> Void,
        currentY: () -> CGFloat,
        setY: (CGFloat) -> Void
    ) -> CGFloat {
        let pStyle = paragraphStyle(isRTL: isRTL)
        let fullAttr = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: pStyle
        ])
        let framesetter = CTFramesetterCreateWithAttributedString(fullAttr)
        var charIndex = 0
        let totalLength = fullAttr.length
        var y = startY

        while charIndex < totalLength {
            var available = maxY - y
            if available < 22 {
                ensureSpace(26)
                y = currentY()
                available = maxY - y
            }
            let path = CGPath(rect: CGRect(x: 0, y: 0, width: contentWidth, height: available), transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: charIndex, length: 0), path, nil)
            let visibleRange = CTFrameGetVisibleStringRange(frame)
            if visibleRange.length == 0 {
                ensureSpace(available + 20)
                y = currentY()
                continue
            }
            let chunkAttr = fullAttr.attributedSubstring(from: NSRange(location: charIndex, length: visibleRange.length))
            let chunkH = ceil(chunkAttr.boundingRect(
                with: CGSize(width: contentWidth, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height) + 4
            chunkAttr.draw(with: CGRect(x: margin, y: y, width: contentWidth, height: chunkH), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            y += chunkH
            setY(y)
            charIndex += visibleRange.length
            if charIndex < totalLength {
                ensureSpace(maxY - y + 24)
                y = currentY()
            }
        }
        return y
    }

    // MARK: - Detailed Chronological Appendix

    private static func drawDetailedAppendix(
        at startY: CGFloat,
        entries: [MoodEntry],
        config: MoodReportConfiguration,
        isRTL: Bool,
        ensureSpace: (CGFloat) -> Void,
        currentY: () -> CGFloat,
        setY: (CGFloat) -> Void
    ) -> CGFloat {
        var y = drawSectionBanner(L10n.string("Chronological Log"), at: startY, isRTL: isRTL)
        y += 10
        setY(y)

        let dtFmt = DateFormatter()
        dtFmt.calendar = config.calendar
        dtFmt.locale = config.locale
        dtFmt.dateStyle = .medium
        dtFmt.timeStyle = .short

        for entry in entries {
            let resolved = entry.resolvedMood
            let dateStr = dtFmt.string(from: entry.date)
            let moodStr: String = {
                if resolved.displayName != resolved.spectrumCategory.displayName {
                    return "\(resolved.displayEmoji) \(resolved.displayName) (\(resolved.spectrumCategory.displayName))"
                }
                return "\(resolved.displayEmoji) \(resolved.displayName)"
            }()
            let tagLine = config.includeTags && !entry.tags.isEmpty
                ? entry.tags.map(\.name).joined(separator: " · ")
                : ""
            let noteText = config.includeNotes
                ? entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
                : ""

            ensureSpace(34)
            y = currentY()
            drawText(
                "\(dateStr)  ·  \(moodStr)",
                in: CGRect(x: margin, y: y, width: contentWidth, height: 17),
                font: UIFont.systemFont(ofSize: 11, weight: .semibold),
                color: inkPrimary,
                isRTL: isRTL
            )
            y += 18

            if !tagLine.isEmpty {
                y = drawParagraph(
                    tagLine,
                    at: y,
                    font: UIFont.systemFont(ofSize: 10.5, weight: .regular),
                    color: accentOlive,
                    isRTL: isRTL
                )
                y += 2
            }

            if !noteText.isEmpty {
                setY(y)
                y = drawWrappedParagraphMultiPage(
                    noteText,
                    at: y,
                    font: UIFont.systemFont(ofSize: 11, weight: .regular),
                    color: inkSecondary,
                    isRTL: isRTL,
                    ensureSpace: ensureSpace,
                    currentY: currentY,
                    setY: setY
                )
            }

            y += 6
            drawHorizontalRule(at: y)
            y += 8
            setY(y)
        }
        return y
    }
}
