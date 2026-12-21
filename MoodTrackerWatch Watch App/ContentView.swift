//
//  ContentView.swift
//  MoodTrackerWatch Watch App
//
//  Watch-native circular wheel mood selector, Today's Timeline, and Breathing trigger
//

import AVFoundation
import SwiftUI
import WatchKit

// MARK: - Mechanical Gear Tick + Haptic Feedback

private final class WatchGearFeedback {
    static let shared = WatchGearFeedback()

    private var player: AVAudioPlayer?

    private init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        let wavData = Self.makeGearTickWAV()
        if let audioPlayer = try? AVAudioPlayer(data: wavData, fileTypeHint: AVFileType.wav.rawValue) {
            audioPlayer.volume = 0.85
            audioPlayer.prepareToPlay()
            player = audioPlayer
        }
    }

    func playTick() {
        WKInterfaceDevice.current().play(.directionUp)
        guard let player else { return }
        if player.isPlaying {
            player.currentTime = 0
        }
        player.play()
    }

    private static func makeGearTickWAV() -> Data {
        let sampleRate: Double = 44100
        let sampleCount = 620 // ~14 ms crisp mechanical tick
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let dataSize = UInt32(sampleCount * Int(numChannels) * Int(bitsPerSample / 8))

        var data = Data()
        data.reserveCapacity(44 + Int(dataSize))

        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: "RIFF".utf8)
        appendLE(UInt32(36) + dataSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLE(UInt32(16))
        appendLE(UInt16(1)) // PCM
        appendLE(numChannels)
        appendLE(UInt32(sampleRate))
        appendLE(UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8))
        appendLE(numChannels * (bitsPerSample / 8))
        appendLE(bitsPerSample)
        data.append(contentsOf: "data".utf8)
        appendLE(dataSize)

        for i in 0..<sampleCount {
            let t = Double(i) / sampleRate
            let envelope = exp(-t * 320.0)
            let tone = sin(2.0 * .pi * 1850.0 * t) * 0.65
                + sin(2.0 * .pi * 3400.0 * t) * 0.35
            let transient = i < 12 ? (1.0 - Double(i) / 12.0) * 0.25 : 0.0
            let sampleValue = max(-1.0, min(1.0, (tone * envelope + transient) * 0.75))
            appendLE(Int16(sampleValue * Double(Int16.max)))
        }

        return data
    }
}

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
    private var visibleRingSlots: [(relativeOffset: Int, optionIndex: Int, option: WatchMoodOption)] {
        let count = options.count
        guard count > 0 else { return [] }
        let slotCount = min(count, 8)
        let offsets: [Int] = slotCount == 8
            ? [0, 1, 2, 3, 4, -3, -2, -1]
            : Array(0..<slotCount)

        return offsets.map { relativeOffset in
            let idx = normalizedIndex(selectedIndex + relativeOffset, count: count)
            return (relativeOffset: relativeOffset, optionIndex: idx, option: options[idx])
        }
    }

    private var wrappedCrownDelta: Double {
        let count = Double(max(options.count, 1))
        var delta = (crownValue - Double(selectedIndex)).truncatingRemainder(dividingBy: count)
        if delta > count / 2.0 { delta -= count }
        if delta < -count / 2.0 { delta += count }
        return delta
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    wheelSection

                    // Selected mood label + compact breathing button
                    HStack(spacing: 8) {
                        Text(selectedOption.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        Button {
                            breathingAccent = Color(watchHex: "8EAD9C")
                            showingBreathing = true
                        } label: {
                            Image(systemName: "wind")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .tint(Color(watchHex: "8EAD9C"))
                        .fixedSize()
                        .accessibilityLabel("Breathing exercise")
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
                                WatchTimelineRow(entry: entry) {
                                    dataManager.deleteEntry(entry)
                                    WKInterfaceDevice.current().play(.click)
                                }
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding(.vertical, 2)
            }
            .toolbar(.hidden, for: .navigationBar)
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
            let side = min(geo.size.width, 194)
            let ringRadius = side * 0.39
            let centerSize = side * 0.41
            let slotCount = max(visibleRingSlots.count, 1)
            let stepDegrees = 360.0 / Double(slotCount)
            let continuousDelta = wrappedCrownDelta

            ZStack {
                // Subtle matte outer track
                Circle()
                    .stroke(selectedOption.color.opacity(0.22), lineWidth: 1.5)
                    .frame(width: ringRadius * 2, height: ringRadius * 2)

                // Ring of emojis
                ForEach(visibleRingSlots, id: \.option.id) { item in
                    let angle = Angle.degrees((Double(item.relativeOffset) - continuousDelta) * stepDegrees - 90.0)
                    let x = cos(angle.radians) * ringRadius
                    let y = sin(angle.radians) * ringRadius
                    let isSelected = item.optionIndex == selectedIndex

                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) {
                            crownValue = Double(item.optionIndex)
                        }
                    } label: {
                        Text(item.option.emoji)
                            .font(.system(size: 26))
                            .scaleEffect(isSelected ? 1.32 : 1.0)
                            .frame(width: 44, height: 44)
                            .background(
                                Circle()
                                    .fill(isSelected ? item.option.color.opacity(0.28) : Color.clear)
                            )
                            .overlay(
                                Circle()
                                    .stroke(isSelected ? item.option.color.opacity(0.85) : Color.clear, lineWidth: 1.5)
                            )
                            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
                    }
                    .buttonStyle(.plain)
                    .offset(x: x, y: y)
                }

                // Central preview circle (tap to save)
                Button {
                    logSelectedMood()
                } label: {
                    ZStack {
                        Circle()
                            .fill(selectedOption.color.opacity(0.24))
                            .frame(width: centerSize, height: centerSize)

                        Circle()
                            .stroke(selectedOption.color.opacity(0.8), lineWidth: 2)
                            .frame(width: centerSize, height: centerSize)

                        Text(selectedOption.emoji)
                            .font(.system(size: 38))
                            .offset(y: -5)

                        VStack {
                            Spacer()
                            Text("Press")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .padding(.bottom, 6)
                        }
                        .frame(width: centerSize, height: centerSize)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Save \(selectedOption.name)")
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity)
            .contentShape(Circle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .local)
                    .onChanged { value in
                        let dx = value.location.x - side / 2
                        let dy = value.location.y - side / 2
                        let angle = atan2(dy, dx)

                        if let prev = lastDragAngle {
                            var delta = angle - prev
                            while delta > .pi { delta -= 2 * .pi }
                            while delta < -.pi { delta += 2 * .pi }

                            let stepAngle = (2.0 * .pi) / Double(slotCount)
                            let count = Double(max(options.count, 1))
                            let next = crownValue - (delta / stepAngle) * 1.35
                            crownValue = ((next.truncatingRemainder(dividingBy: count)) + count)
                                .truncatingRemainder(dividingBy: count)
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
            .onChange(of: selectedIndex) { _ in
                WatchGearFeedback.shared.playTick()
            }
        }
        .frame(height: 192)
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
    let onDelete: () -> Void

    @State private var dragOffset: CGFloat = 0
    @State private var isRevealed: Bool = false

    var body: some View {
        ZStack(alignment: .trailing) {
            if dragOffset < -6 {
                Button(role: .destructive) {
                    withAnimation(.easeOut(duration: 0.2)) {
                        dragOffset = 0
                        isRevealed = false
                        onDelete()
                    }
                } label: {
                    Image(systemName: "trash.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44)
                        .frame(maxHeight: .infinity)
                        .background(Color.red)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
                .opacity(min(1.0, max(0.0, Double((-dragOffset - 6) / 24.0))))
                .accessibilityLabel("Delete entry")
            }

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
            .offset(x: dragOffset)
            .onTapGesture {
                if isRevealed {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        dragOffset = 0
                        isRevealed = false
                    }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .local)
                    .onChanged { value in
                        let base: CGFloat = isRevealed ? -50 : 0
                        let proposed = base + value.translation.width
                        dragOffset = min(0, max(proposed, -92))
                    }
                    .onEnded { _ in
                        if dragOffset < -65 {
                            WKInterfaceDevice.current().play(.click)
                            withAnimation(.easeOut(duration: 0.2)) {
                                onDelete()
                            }
                        } else if dragOffset < -28 {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                dragOffset = -50
                                isRevealed = true
                            }
                        } else {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                dragOffset = 0
                                isRevealed = false
                            }
                        }
                    }
            )
        }
        .clipped()
    }
}

#Preview {
    ContentView()
}
