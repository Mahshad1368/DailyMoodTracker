//
//  ContentView.swift
//  MoodTrackerWatch Watch App
//
//  Watch-native circular wheel mood selector, Today's Timeline, and Breathing trigger
//

import SwiftUI
import WatchKit

struct ContentView: View {
    @StateObject private var dataManager = WatchDataManager.shared

    @State private var crownValue: Double = 0
    @State private var lastDragAngle: Double?
    @State private var showingBreathing = false
    @State private var breathingAccent: Color = Color(watchHex: "8EAD9C")
    @State private var loggedBannerText: String?

    private var options: [WatchMoodOption] {
        dataManager.moodOptions
    }

    private var selectedIndex: Int {
        normalizedIndex(Int(crownValue.rounded()), count: options.count)
    }

    private var selectedOption: WatchMoodOption {
        let count = options.count
        guard count > 0 else { return WatchMoodOption.coreSpectrumOptions[0] }
        return options[normalizedIndex(selectedIndex, count: count)]
    }

    /// Up to 8 visible ring slots centered around the active mood so > 8 moods never overlap on 40mm–49mm screens.
    private var visibleRingSlots: [(slot: Int, optionIndex: Int, option: WatchMoodOption)] {
        let count = options.count
        guard count > 0 else { return [] }
        let slotCount = min(count, 8)
        let offsets: [Int] = slotCount == 8
            ? [0, 1, 2, 3, 4, -3, -2, -1]
            : Array(0..<slotCount)

        return offsets.enumerated().map { slotPosition, relativeOffset in
            let idx = normalizedIndex(selectedIndex + relativeOffset, count: count)
            return (slot: slotPosition, optionIndex: idx, option: options[idx])
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    wheelSection

                    // Selected mood label + quick actions
                    VStack(spacing: 6) {
                        Text(selectedOption.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            Button {
                                logSelectedMood()
                            } label: {
                                Text("Log")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedOption.color)

                            Button {
                                breathingAccent = Color(watchHex: "8EAD9C")
                                showingBreathing = true
                            } label: {
                                Image(systemName: "wind")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(Color(watchHex: "8EAD9C"))
                            .accessibilityLabel("Breathing exercise")
                        }
                    }
                    .padding(.horizontal, 6)

                    if let banner = loggedBannerText {
                        Text(banner)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(selectedOption.color)
                            .transition(.opacity)
                    }

                    // Today's Timeline
                    if !dataManager.todayEntries.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Today")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(dataManager.todayEntries.count)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 4)

                            ForEach(dataManager.todayEntries.prefix(6)) { entry in
                                WatchTimelineRow(entry: entry)
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding(.vertical, 4)
            }
            .navigationTitle("MoodFlex")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showingBreathing) {
            NavigationStack {
                WatchBreathingView(accentColor: breathingAccent)
            }
        }
        .onAppear {
            dataManager.loadEntries()
        }
    }

    // MARK: - Circular Wheel Selector

    private var wheelSection: some View {
        GeometryReader { geo in
            let side = min(geo.size.width - 2, 184)
            let ringRadius = side * 0.37
            let centerSize = side * 0.42

            ZStack {
                // Subtle matte outer track
                Circle()
                    .stroke(selectedOption.color.opacity(0.22), lineWidth: 1.5)
                    .frame(width: ringRadius * 2, height: ringRadius * 2)

                // Ring of emojis
                ForEach(visibleRingSlots, id: \.option.id) { item in
                    let angle = Angle.degrees(Double(item.slot) * (360.0 / Double(max(visibleRingSlots.count, 1))) - 90.0)
                    let x = cos(angle.radians) * ringRadius
                    let y = sin(angle.radians) * ringRadius
                    let isSelected = item.optionIndex == selectedIndex

                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            crownValue = Double(item.optionIndex)
                        }
                        WKInterfaceDevice.current().play(.click)
                    } label: {
                        Text(item.option.emoji)
                            .font(.system(size: 22))
                            .scaleEffect(isSelected ? 1.3 : 1.0)
                            .frame(width: 34, height: 34)
                            .background(
                                Circle()
                                    .fill(isSelected ? item.option.color.opacity(0.28) : Color.clear)
                            )
                            .overlay(
                                Circle()
                                    .stroke(isSelected ? item.option.color.opacity(0.85) : Color.clear, lineWidth: 1.5)
                            )
                            .animation(.spring(response: 0.28, dampingFraction: 0.68), value: isSelected)
                    }
                    .buttonStyle(.plain)
                    .offset(x: x, y: y)
                }

                // Central preview circle (tap to save)
                Button {
                    logSelectedMood()
                } label: {
                    ZStack(alignment: .bottom) {
                        ZStack {
                            Circle()
                                .fill(selectedOption.color.opacity(0.24))
                                .frame(width: centerSize, height: centerSize)

                            Circle()
                                .stroke(selectedOption.color.opacity(0.8), lineWidth: 2)
                                .frame(width: centerSize, height: centerSize)

                            Text(selectedOption.emoji)
                                .font(.system(size: 34))
                                .offset(y: -4)
                        }

                        Text("Save")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(selectedOption.color)
                            )
                            .offset(y: 6)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Save \(selectedOption.name)")
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .local)
                    .onChanged { value in
                        let dx = value.location.x - side / 2
                        let dy = value.location.y - side / 2
                        let angle = atan2(dy, dx)

                        if let prev = lastDragAngle {
                            var delta = angle - prev
                            while delta > .pi { delta -= 2 * .pi }
                            while delta < -.pi { delta += 2 * .pi }

                            let slotCount = Double(max(visibleRingSlots.count, 1))
                            let stepAngle = (2.0 * .pi) / slotCount
                            let prevIndex = selectedIndex
                            let count = Double(max(options.count, 1))
                            let next = crownValue + delta / stepAngle
                            crownValue = ((next.truncatingRemainder(dividingBy: count)) + count)
                                .truncatingRemainder(dividingBy: count)

                            if selectedIndex != prevIndex {
                                WKInterfaceDevice.current().play(.click)
                            }
                        }
                        lastDragAngle = angle
                    }
                    .onEnded { _ in
                        lastDragAngle = nil
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                            crownValue = Double(selectedIndex)
                        }
                    }
            )
            .focusable(true)
            .digitalCrownRotation(
                $crownValue,
                from: 0,
                through: Double(max(options.count, 1)),
                by: 1,
                sensitivity: .medium,
                isContinuous: true,
                isHapticFeedbackEnabled: true
            )
        }
        .frame(height: 184)
    }

    // MARK: - Actions

    private func logSelectedMood() {
        let option = selectedOption
        dataManager.logMood(option)
        WKInterfaceDevice.current().play(.success)

        withAnimation(.easeInOut(duration: 0.2)) {
            loggedBannerText = "\(option.emoji) Saved"
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation(.easeOut(duration: 0.25)) {
                loggedBannerText = nil
            }
        }

        if option.triggersBreathing {
            breathingAccent = option.color
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                showingBreathing = true
            }
        }
    }

    private func normalizedIndex(_ raw: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((raw % count) + count) % count
    }
}

// MARK: - Timeline Entry Row

struct WatchTimelineRow: View {
    let entry: WatchTimelineEntry

    var body: some View {
        HStack(spacing: 8) {
            if let clayAsset = entry.clayAssetName {
                Image(clayAsset)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
            } else {
                Text(entry.displayEmoji)
                    .font(.system(size: 20))
                    .frame(width: 24, height: 24)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.displayName)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)

                Text(entry.formattedTime)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(entry.accentColor.opacity(0.14))
        .cornerRadius(8)
    }
}

#Preview {
    ContentView()
}
