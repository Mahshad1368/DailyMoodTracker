//
//  WatchBreathingView.swift
//  MoodTrackerWatch Watch App
//
//  4-4-4-4 Box Breathing exercise with clay mood assets for watchOS 9.0+
//

import SwiftUI
import WatchKit

struct WatchBreathingView: View {
    @Environment(\.dismiss) private var dismiss

    var accentColor: Color = Color(watchHex: "8EAD9C")

    private enum Phase: Int, CaseIterable {
        case breatheIn = 0
        case holdIn = 1
        case breatheOut = 2
        case holdOut = 3

        var title: String {
            switch self {
            case .breatheIn: return "Breathe in"
            case .holdIn: return "Hold"
            case .breatheOut: return "Breathe out"
            case .holdOut: return "Hold"
            }
        }

        var clayAsset: String {
            switch self {
            case .breatheIn: return "mood_breathe_in"
            case .holdIn: return "mood_relieved"
            case .breatheOut: return "mood_breathe_out"
            case .holdOut: return "mood_happy"
            }
        }

        var targetScale: CGFloat {
            switch self {
            case .breatheIn, .holdIn: return 1.0
            case .breatheOut, .holdOut: return 0.72
            }
        }
    }

    private let totalCycles = 3
    private let phaseDuration: Int = 4

    @State private var currentCycle: Int = 0
    @State private var phase: Phase = .breatheIn
    @State private var secondsRemaining: Int = 4
    @State private var isPaused: Bool = false
    @State private var isCompleted: Bool = false
    @State private var ringScale: CGFloat = 0.72

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 8) {
            if isCompleted {
                completedView
            } else {
                activeBreathingView
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .navigationTitle("Breathe")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            startPhase(.breatheIn)
        }
        .onReceive(timer) { _ in
            tick()
        }
    }

    private var activeBreathingView: some View {
        VStack(spacing: 8) {
            // 3-cycle progress dots
            HStack(spacing: 6) {
                ForEach(0..<totalCycles, id: \.self) { index in
                    Circle()
                        .fill(index < currentCycle ? accentColor : (index == currentCycle ? accentColor.opacity(0.65) : Color.secondary.opacity(0.28)))
                        .frame(width: 7, height: 7)
                }
            }

            // Animated ring + clay asset (no tint)
            ZStack {
                Circle()
                    .stroke(accentColor.opacity(0.25), lineWidth: 5)
                    .frame(width: 86, height: 86)

                Circle()
                    .fill(accentColor.opacity(0.16))
                    .frame(width: 82, height: 82)
                    .scaleEffect(ringScale)

                Circle()
                    .stroke(accentColor.opacity(0.75), lineWidth: 3)
                    .frame(width: 82, height: 82)
                    .scaleEffect(ringScale)

                Image(phase.clayAsset)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
            }
            .frame(height: 90)

            // Phase label & countdown
            HStack(spacing: 6) {
                Text(phase.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text("\(secondsRemaining)s")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            // Pause / Play toggle
            HStack(spacing: 12) {
                Button {
                    isPaused.toggle()
                    WKInterfaceDevice.current().play(.click)
                } label: {
                    Label(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill")
                        .font(.caption2.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(accentColor)
            }
        }
    }

    private var completedView: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.18))
                    .frame(width: 76, height: 76)

                Image("mood_touched")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 48, height: 48)
            }

            Text("Well done")
                .font(.headline)

            Text("3 cycles complete")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Button("Done") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .tint(accentColor)
        }
    }

    private func startPhase(_ nextPhase: Phase) {
        phase = nextPhase
        secondsRemaining = phaseDuration
        withAnimation(.easeInOut(duration: Double(phaseDuration))) {
            ringScale = nextPhase.targetScale
        }
    }

    private func tick() {
        guard !isPaused, !isCompleted else { return }

        if secondsRemaining > 1 {
            secondsRemaining -= 1
            return
        }

        // Advance to next phase
        let nextRaw = phase.rawValue + 1
        if let nextPhase = Phase(rawValue: nextRaw) {
            WKInterfaceDevice.current().play(nextPhase == .breatheIn ? .directionUp : .click)
            startPhase(nextPhase)
        } else {
            // Completed one full 4-4-4-4 cycle
            if currentCycle + 1 < totalCycles {
                currentCycle += 1
                WKInterfaceDevice.current().play(.directionUp)
                startPhase(.breatheIn)
            } else {
                isCompleted = true
                WKInterfaceDevice.current().play(.success)
            }
        }
    }
}

#Preview {
    WatchBreathingView()
}
