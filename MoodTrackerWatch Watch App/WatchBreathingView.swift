//
//  WatchBreathingView.swift
//  MoodTrackerWatch Watch App
//
//  4-4-4-4 Box Breathing exercise with clay mood assets for watchOS 9.0+
//

import AVFoundation
import SwiftUI
import WatchKit

// MARK: - Vocal-Tract Formant Breathing Sound Engine

private final class WatchBreathSoundEngine {
    static let shared = WatchBreathSoundEngine()

    private var inhalePlayer: AVAudioPlayer?
    private var exhalePlayer: AVAudioPlayer?
    private var activePlayer: AVAudioPlayer?

    private init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        let inhaleData = Self.makeBreathWAV(duration: 2.2, isInhale: true)
        if let player = try? AVAudioPlayer(data: inhaleData, fileTypeHint: AVFileType.wav.rawValue) {
            player.volume = 0.85
            player.prepareToPlay()
            inhalePlayer = player
        }

        let exhaleData = Self.makeBreathWAV(duration: 2.8, isInhale: false)
        if let player = try? AVAudioPlayer(data: exhaleData, fileTypeHint: AVFileType.wav.rawValue) {
            player.volume = 0.85
            player.prepareToPlay()
            exhalePlayer = player
        }
    }

    func playInhale(enabled: Bool) {
        stop()
        guard enabled, let player = inhalePlayer else { return }
        player.currentTime = 0
        player.play()
        activePlayer = player
    }

    func playExhale(enabled: Bool) {
        stop()
        guard enabled, let player = exhalePlayer else { return }
        player.currentTime = 0
        player.play()
        activePlayer = player
    }

    func pause() {
        activePlayer?.pause()
    }

    func resume(enabled: Bool) {
        guard enabled else {
            stop()
            return
        }
        activePlayer?.play()
    }

    func stop() {
        inhalePlayer?.stop()
        inhalePlayer?.currentTime = 0
        exhalePlayer?.stop()
        exhalePlayer?.currentTime = 0
        activePlayer = nil
    }

    /// Synthesizes 22,050 Hz mono 16-bit PCM WAV with human vocal-tract formants and zero sub-300Hz rumble.
    private static func makeBreathWAV(duration: Double, isInhale: Bool) -> Data {
        let sampleRate: Double = 22050
        let sampleCount = Int(sampleRate * duration)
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

        // Second-order biquad filter state
        struct Biquad {
            let b0, b1, b2, a1, a2: Double
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

            static func bandpass(freq: Double, q: Double, sampleRate: Double) -> Biquad {
                let w0 = 2.0 * .pi * freq / sampleRate
                let alpha = sin(w0) / (2.0 * q)
                let a0 = 1.0 + alpha
                return Biquad(
                    b0: alpha / a0,
                    b1: 0.0,
                    b2: -alpha / a0,
                    a1: (-2.0 * cos(w0)) / a0,
                    a2: (1.0 - alpha) / a0
                )
            }

            static func highpass(freq: Double, q: Double, sampleRate: Double) -> Biquad {
                let w0 = 2.0 * .pi * freq / sampleRate
                let cosW = cos(w0)
                let alpha = sin(w0) / (2.0 * q)
                let a0 = 1.0 + alpha
                return Biquad(
                    b0: ((1.0 + cosW) / 2.0) / a0,
                    b1: -(1.0 + cosW) / a0,
                    b2: ((1.0 + cosW) / 2.0) / a0,
                    a1: (-2.0 * cosW) / a0,
                    a2: (1.0 - alpha) / a0
                )
            }

            mutating func process(_ x: Double) -> Double {
                let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
                x2 = x1
                x1 = x
                y2 = y1
                y1 = y
                return y
            }
        }

        // Vocal-tract formants (all well above 300 Hz; HPF at 320 Hz eliminates sub-300Hz rumble)
        var f1 = Biquad.bandpass(freq: isInhale ? 520 : 420, q: isInhale ? 5.0 : 4.5, sampleRate: sampleRate)
        var f2 = Biquad.bandpass(freq: isInhale ? 1450 : 1150, q: isInhale ? 6.0 : 5.5, sampleRate: sampleRate)
        var f3 = Biquad.bandpass(freq: isInhale ? 2550 : 2200, q: 7.0, sampleRate: sampleRate)
        var hpf = Biquad.highpass(freq: 320, q: 0.707, sampleRate: sampleRate)

        // Deterministic xorshift64 PRNG for smooth white-noise breath aspiration
        var rngState: UInt64 = isInhale ? 0x9E3779B97F4A7C15 : 0xBF58476D1CE4E5B9
        func nextWhiteNoise() -> Double {
            rngState ^= rngState << 13
            rngState ^= rngState >> 7
            rngState ^= rngState << 17
            let unit = Double(rngState & 0xFFFF_FFFF) / Double(UInt32.max)
            return unit * 2.0 - 1.0
        }

        var rawSamples = [Double](repeating: 0.0, count: sampleCount)
        var peak: Double = 1e-6

        for i in 0..<sampleCount {
            let u = Double(i) / Double(max(sampleCount - 1, 1))
            let env: Double
            if isInhale {
                // Gentle swell peaking around 65% of inhale
                let rise = pow(sin(.pi * min(u / 0.65, 1.0) * 0.5), 1.5)
                let fall = u > 0.65 ? pow(cos(.pi * ((u - 0.65) / 0.35) * 0.5), 1.4) : 1.0
                env = rise * fall
            } else {
                // Soft sigh: quick warm onset, long relaxing decay
                let attack = min(u / 0.14, 1.0)
                let smoothAttack = attack * attack * (3.0 - 2.0 * attack)
                let decay = pow(1.0 - u, 1.65)
                env = smoothAttack * decay
            }

            let noise = nextWhiteNoise()
            let formantSum = f1.process(noise) * 0.62
                + f2.process(noise) * 0.28
                + f3.process(noise) * 0.14
            let filtered = hpf.process(formantSum) * env
            rawSamples[i] = filtered
            let mag = abs(filtered)
            if mag > peak { peak = mag }
        }

        let normScale = 0.52 / peak
        for sample in rawSamples {
            let clamped = max(-1.0, min(1.0, sample * normScale))
            appendLE(Int16(clamped * Double(Int16.max)))
        }

        return data
    }
}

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

        var durationSeconds: Int {
            switch self {
            case .holdIn, .holdOut: return 2
            case .breatheIn, .breatheOut: return 4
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
    @AppStorage("watchBreathingSoundEnabled") private var soundEnabled: Bool = true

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
        .onDisappear {
            WatchBreathSoundEngine.shared.stop()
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

            // Pause / Play toggle + Speaker toggle
            HStack(spacing: 8) {
                Button {
                    isPaused.toggle()
                    WKInterfaceDevice.current().play(.click)
                    if isPaused {
                        WatchBreathSoundEngine.shared.pause()
                    } else {
                        WatchBreathSoundEngine.shared.resume(enabled: soundEnabled)
                    }
                } label: {
                    Label(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill")
                        .font(.caption2.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(accentColor)

                Button {
                    soundEnabled.toggle()
                    WKInterfaceDevice.current().play(.click)
                    if !soundEnabled {
                        WatchBreathSoundEngine.shared.stop()
                    }
                } label: {
                    Image(systemName: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(accentColor)
                .fixedSize()
                .accessibilityLabel(soundEnabled ? "Mute breathing sound" : "Unmute breathing sound")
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
        secondsRemaining = nextPhase.durationSeconds
        switch nextPhase {
        case .breatheIn:
            WatchBreathSoundEngine.shared.playInhale(enabled: soundEnabled)
        case .breatheOut:
            WatchBreathSoundEngine.shared.playExhale(enabled: soundEnabled)
        case .holdIn, .holdOut:
            WatchBreathSoundEngine.shared.stop()
        }
        withAnimation(.easeInOut(duration: Double(nextPhase.durationSeconds))) {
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
                WatchBreathSoundEngine.shared.stop()
                WKInterfaceDevice.current().play(.success)
            }
        }
    }
}

#Preview {
    WatchBreathingView()
}
