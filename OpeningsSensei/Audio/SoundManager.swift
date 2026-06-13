//
//  SoundManager.swift
//  OpeningsSensei
//
//  Plays a short move / capture click on each move. The audio is synthesized
//  at runtime (a damped tone with a touch of noise) so no audio files are
//  bundled. Honours a user preference and the device mute switch.
//

import Foundation
import AVFoundation

@MainActor
final class SoundManager {
    static let shared = SoundManager()

    private var movePlayer: AVAudioPlayer?
    private var capturePlayer: AVAudioPlayer?

    /// Backed by the same UserDefaults key as the @AppStorage toggle in the UI.
    static let enabledKey = "soundEnabled"
    var isEnabled: Bool {
        (UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool) ?? true
    }

    private init() {
        configureSession()
        let wav = AVFileType.wav.rawValue
        // Deep wooden "thock", à la chess.com / Lichess: low fundamental, short
        // onset transient, quick decay. Capture is lower and a touch heavier.
        movePlayer = try? AVAudioPlayer(
            data: Self.thock(freq: 196, dur: 0.16, tau: 0.052, click: 0.22), fileTypeHint: wav)
        capturePlayer = try? AVAudioPlayer(
            data: Self.thock(freq: 147, dur: 0.20, tau: 0.066, click: 0.40), fileTypeHint: wav)
        movePlayer?.volume = 1.0
        capturePlayer?.volume = 1.0
        movePlayer?.prepareToPlay()
        capturePlayer?.prepareToPlay()
    }

    private func configureSession() {
        // .playback: plays even when the ring/silent switch is on (like Lichess);
        // .mixWithOthers so we never interrupt the user's music.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    func play(capture: Bool) {
        guard isEnabled else { return }
        // Make sure the session is active (it can be deactivated by interruptions).
        try? AVAudioSession.sharedInstance().setActive(true)
        let player = capture ? capturePlayer : movePlayer
        player?.currentTime = 0
        player?.play()
    }

    // MARK: Synthesis

    /// A deep wooden "thock": a low body tone (fundamental + soft 2nd partial)
    /// with a brief downward pitch glide, plus a very short noise transient at
    /// the onset for the "knock". `click` controls how pronounced that onset is.
    private static func thock(freq: Double, dur: Double, tau: Double, click: Double) -> Data {
        let sampleRate = 44_100
        let count = Int(dur * Double(sampleRate))
        var samples = [Int16](); samples.reserveCapacity(count)
        var rng = SystemRandomNumberGenerator()

        var phase = 0.0
        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)

            // Pitch starts a little higher and settles fast → percussive feel.
            let f = freq * (1.0 + 0.6 * exp(-t / 0.009))
            phase += 2 * .pi * f / Double(sampleRate)

            let envelope = exp(-t / tau)
            let attack = min(1.0, t / 0.001)
            let body = sin(phase) + 0.25 * sin(2 * phase)   // low body with gentle harmonic

            let onset = exp(-t / 0.0022)                     // ~2 ms knock
            let noise = Double.random(in: -1...1, using: &rng) * onset * click

            let value = max(-1, min(1, envelope * attack * 0.9 * body + noise)) * 0.55
            samples.append(Int16(value * 32_767))
        }
        return wav(samples, sampleRate: sampleRate)
    }

    /// Wrap 16-bit mono PCM samples in a WAV container.
    private static func wav(_ samples: [Int16], sampleRate: Int) -> Data {
        var data = Data()
        let dataSize = samples.count * 2

        func str(_ s: String) { data.append(s.data(using: .ascii)!) }
        func u32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }

        str("RIFF"); u32(UInt32(36 + dataSize)); str("WAVE")
        str("fmt "); u32(16); u16(1); u16(1)
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        str("data"); u32(UInt32(dataSize))
        for s in samples { var x = s.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        return data
    }
}
