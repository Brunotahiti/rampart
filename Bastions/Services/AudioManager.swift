import AVFoundation

enum Sound: CaseIterable {
    case tap, place, rotate, invalid, fire, impact, wallBreak, enemyDown
    case crystalHit, shield, repair, upgrade, victory, defeat
}

enum MusicTheme {
    case calm, siege
}

/// Tous les sons sont synthétisés au lancement : aucun fichier audio n'est requis.
/// Si le moteur audio ne démarre pas, le jeu continue simplement en silence.
final class AudioManager {
    static let shared = AudioManager()

    private let engine = AVAudioEngine()
    private let sfxMixer = AVAudioMixerNode()
    private let musicNode = AVAudioPlayerNode()
    private let siegeNode = AVAudioPlayerNode()
    private var siegeBuffer: AVAudioPCMBuffer?
    private var theme = MusicTheme.calm
    /// 0 = ambiance calme, 1 = thème de siège.
    private var mix: Float = 0
    private var fadeTimer: Timer?
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [Sound: AVAudioPCMBuffer] = [:]
    private var musicBuffer: AVAudioPCMBuffer?
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private var ready = false
    private var started = false
    private var nextPlayer = 0
    private var settings = GameSettings()
    /// Voix des créatures : deux lecteurs par camp, jamais interrompus. Une voix demandée
    /// quand les deux lecteurs de son camp parlent déjà est simplement sautée.
    private var voiceSlots: [(node: AVAudioPlayerNode, faction: Faction, busyUntil: TimeInterval)] = []
    private var voiceBuffers: [VoiceLine: [AVAudioPCMBuffer]] = [:]

    private init() {}

    func start() {
        guard !started, let format else { return }
        started = true
        settings = ProgressStore.shared.data.settings

        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        engine.attach(sfxMixer)
        engine.connect(sfxMixer, to: engine.mainMixerNode, format: format)
        engine.attach(musicNode)
        engine.connect(musicNode, to: engine.mainMixerNode, format: format)
        engine.attach(siegeNode)
        engine.connect(siegeNode, to: engine.mainMixerNode, format: format)
        for _ in 0..<8 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: sfxMixer, format: format)
            players.append(node)
        }
        for faction in [Faction.bricolo, .bricolo, .ronchon, .ronchon] {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: sfxMixer, format: format)
            voiceSlots.append((node, faction, 0))
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            var made: [Sound: AVAudioPCMBuffer] = [:]
            for sound in Sound.allCases {
                made[sound] = Synth.buffer(for: sound, format: format)
            }
            var voices: [VoiceLine: [AVAudioPCMBuffer]] = [:]
            for line in VoiceLine.allCases {
                voices[line] = (0..<VoiceSynth.variants).compactMap {
                    Synth.pack(VoiceSynth.samples(line, variant: $0), format: format)
                }
            }
            let music = Synth.musicLoop(format: format)
            let siege = Synth.siegeLoop(format: format)
            DispatchQueue.main.async {
                self.buffers = made
                self.voiceBuffers = voices
                self.musicBuffer = music
                self.siegeBuffer = siege
                self.ready = true
                self.resume()
            }
        }
    }

    /// À rappeler au retour au premier plan : le moteur peut avoir été arrêté par le système.
    func resume() {
        guard ready else { return }
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                return
            }
        }
        applyVolumes()
        if !musicNode.isPlaying, let musicBuffer {
            musicNode.scheduleBuffer(musicBuffer, at: nil, options: .loops)
            musicNode.play()
        }
        if !siegeNode.isPlaying, let siegeBuffer {
            siegeNode.scheduleBuffer(siegeBuffer, at: nil, options: .loops)
            siegeNode.play()
        }
    }

    /// Fondu enchaîné d'une seconde entre l'ambiance calme et le thème de siège.
    func setTheme(_ new: MusicTheme) {
        guard new != theme else { return }
        theme = new
        fadeTimer?.invalidate()
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            let goal: Float = self.theme == .siege ? 1 : 0
            self.mix += (goal > self.mix ? 1 : -1) * 0.05
            if abs(self.mix - goal) < 0.05 {
                self.mix = goal
                timer.invalidate()
            }
            self.applyVolumes()
        }
    }

    func apply(_ new: GameSettings) {
        settings = new
        applyVolumes()
    }

    private func applyVolumes() {
        sfxMixer.outputVolume = Float(settings.sfxVolume)
        musicNode.volume = Float(settings.musicVolume) * 0.55 * (1 - mix)
        siegeNode.volume = Float(settings.musicVolume) * 0.6 * mix
    }

    func play(_ sound: Sound, volume: Float = 1) {
        guard ready, engine.isRunning, settings.sfxVolume > 0.01, let buffer = buffers[sound] else { return }
        let node = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        node.volume = volume
        node.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !node.isPlaying { node.play() }
    }

    func play(_ line: VoiceLine) {
        guard ready, engine.isRunning, settings.sfxVolume > 0.01,
              let buffer = voiceBuffers[line]?.randomElement() else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // La chanson de victoire et les sanglots de fin ne sont jamais sautés : ils coupent
        // la voix de leur camp qui finit le plus tôt.
        let essential = line == .bricoloSong || line == .bricoloSob
        let free = voiceSlots.indices.first { voiceSlots[$0].faction == line.faction && voiceSlots[$0].busyUntil <= now }
        let oldest = voiceSlots.indices.filter { voiceSlots[$0].faction == line.faction }
            .min { voiceSlots[$0].busyUntil < voiceSlots[$1].busyUntil }
        guard let slot = free ?? (essential ? oldest : nil) else { return }
        let node = voiceSlots[slot].node
        voiceSlots[slot].busyUntil = now + Double(buffer.frameLength) / Synth.rate
        node.scheduleBuffer(buffer, at: nil, options: free == nil ? .interrupts : [])
        if !node.isPlaying { node.play() }
    }
}

private enum Synth {
    static let rate = 44_100.0

    static func make(_ duration: Double, format: AVAudioFormat, _ sample: (Double) -> Double) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(duration * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        let fade = 0.004
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            // Courtes rampes d'entrée et de sortie pour éviter les clics.
            let edge = min(1, t / fade, (duration - t) / fade)
            channel[i] = Float(max(-1, min(1, sample(t) * edge)))
        }
        return buffer
    }

    static func tone(_ f: Double, _ t: Double) -> Double { sin(2 * .pi * f * t) }

    static func sweep(_ f0: Double, _ f1: Double, _ t: Double, _ duration: Double) -> Double {
        let k = (f1 - f0) / duration
        return sin(2 * .pi * (f0 * t + 0.5 * k * t * t))
    }

    static func notes(_ freqs: [Double], step: Double, decay: Double, _ t: Double) -> Double {
        var out = 0.0
        for (i, f) in freqs.enumerated() {
            let local = t - Double(i) * step
            if local >= 0 {
                out += (tone(f, local) + 0.3 * tone(f * 2, local)) * exp(-local * decay)
            }
        }
        return out * 0.35
    }

    static func buffer(for sound: Sound, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        var low = 0.0
        var seed: UInt64 = 0x1234_5678
        // Bruit blanc filtré passe-bas : la base des tirs, impacts et éboulements.
        func noise(_ smoothing: Double) -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let white = Double(seed >> 33) / Double(1 << 30) - 1
            low += (white - low) * smoothing
            return low
        }

        switch sound {
        case .tap:
            return make(0.06, format: format) { t in tone(660, t) * exp(-t * 60) * 0.4 }
        case .place:
            return make(0.16, format: format) { t in
                (sweep(190, 110, t, 0.16) * 0.7 + noise(0.5) * 0.3) * exp(-t * 26) * 0.8
            }
        case .rotate:
            return make(0.09, format: format) { t in sweep(520, 760, t, 0.09) * exp(-t * 30) * 0.35 }
        case .invalid:
            return make(0.16, format: format) { t in
                (tone(150, t) > 0 ? 1.0 : -1.0) * exp(-t * 16) * 0.22
            }
        case .fire:
            return make(0.4, format: format) { t in
                (noise(0.18) * 1.4 * exp(-t * 12) + sweep(120, 45, t, 0.4) * exp(-t * 8)) * 0.7
            }
        case .impact:
            return make(0.3, format: format) { t in
                (noise(0.25) * exp(-t * 14) + tone(70, t) * exp(-t * 12) * 0.8) * 0.7
            }
        case .wallBreak:
            return make(0.45, format: format) { t in
                noise(0.35) * (0.6 + 0.4 * tone(23, t)) * exp(-t * 7) * 0.9
            }
        case .enemyDown:
            return make(0.55, format: format) { t in
                (noise(0.2) * exp(-t * 7) + sweep(420, 70, t, 0.55) * exp(-t * 5) * 0.6) * 0.7
            }
        case .crystalHit:
            return make(0.45, format: format) { t in
                (tone(1244, t) + 0.6 * tone(1865, t) + 0.4 * tone(2489, t)) * exp(-t * 9) * 0.25
            }
        case .shield:
            return make(0.3, format: format) { t in
                tone(880, t) * (0.6 + 0.4 * tone(28, t)) * exp(-t * 9) * 0.3
            }
        case .repair:
            return make(0.22, format: format) { t in
                notes([1568, 1760], step: 0.09, decay: 34, t)
            }
        case .upgrade:
            return make(0.5, format: format) { t in
                notes([523.25, 659.25, 783.99], step: 0.09, decay: 9, t)
            }
        case .victory:
            return make(1.2, format: format) { t in
                notes([523.25, 659.25, 783.99, 1046.5], step: 0.14, decay: 4, t)
            }
        case .defeat:
            return make(1.2, format: format) { t in
                notes([440, 349.23, 293.66, 220], step: 0.2, decay: 4, t)
            }
        }
    }

    /// Boucle d'ambiance : nappes sur quatre accords et notes pincées éparses.
    /// Chaque enveloppe s'annule aux bornes d'une mesure, ce qui rend la boucle sans couture.
    static func musicLoop(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let bar = 4.8
        let chords: [[Double]] = [
            [110, 220, 261.63, 329.63],
            [87.31, 174.61, 220, 261.63],
            [130.81, 261.63, 329.63, 392],
            [98, 196, 246.94, 293.66]
        ]
        let total = bar * Double(chords.count)
        let frames = Int(total * rate)
        var data = [Float](repeating: 0, count: frames)

        for (index, chord) in chords.enumerated() {
            let start = Int(Double(index) * bar * rate)
            let length = Int(bar * rate)
            for i in 0..<length {
                let t = Double(i) / rate
                let env = pow(sin(.pi * t / bar), 2)
                var value = 0.0
                for (n, f) in chord.enumerated() {
                    value += (tone(f, t) + 0.5 * tone(f * 1.003, t)) * (n == 0 ? 0.5 : 0.3)
                }
                data[start + i] += Float(value * env * 0.11)
            }
        }

        var rng = SeededRNG(seed: 77)
        let step = bar / 8
        for slot in 0..<(chords.count * 8) where rng.chance(0.5) && slot % 8 != 7 {
            let chord = chords[slot / 8]
            let f = chord[1 + rng.int(3)] * 2
            let start = Int(Double(slot) * step * rate)
            let length = Int(0.9 * rate)
            for i in 0..<length where start + i < frames {
                let t = Double(i) / rate
                let env = min(1, t / 0.01) * exp(-t * 5)
                data[start + i] += Float((tone(f, t) + 0.25 * tone(f * 2, t)) * env * 0.09)
            }
        }

        return pack(data, format: format)
    }

    static func pack(_ data: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(data.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(data.count)
        for i in 0..<data.count {
            channel[i] = max(-1, min(1, data[i]))
        }
        return buffer
    }

    /// Thème de siège original : marche en ré mineur (Dm – C – B♭ – A), tambours,
    /// basse en croches et fanfare en arpèges. Toutes les notes s'éteignent avant la fin
    /// de leur temps, ce qui garde la boucle sans couture.
    static func siegeLoop(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let beat = 60.0 / 112.0
        let bars = 8
        let total = Double(bars * 4) * beat
        let frames = Int(total * rate)
        var data = [Float](repeating: 0, count: frames)
        var seed: UInt64 = 0xBA57_10A5
        var low = 0.0

        func add(_ start: Double, _ length: Double, _ gain: Double, _ wave: (Double) -> Double) {
            let first = Int(start * rate)
            let count = Int(length * rate)
            let fade = 0.004
            for i in 0..<count where first + i < frames {
                let t = Double(i) / rate
                let edge = min(1, t / fade, (length - t) / fade)
                data[first + i] += Float(wave(t) * gain * edge)
            }
        }
        func noise() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let white = Double(seed >> 33) / Double(1 << 30) - 1
            low += (white - low) * 0.45
            return low
        }
        func drum(_ at: Double, _ gain: Double) {
            add(at, 0.16, gain) { t in noise() * exp(-t * 26) + tone(190, t) * exp(-t * 34) * 0.5 }
        }

        let roots = [73.42, 65.41, 58.27, 55.0]
        let chords: [[Double]] = [[146.83, 174.61, 220.0], [130.81, 164.81, 196.0],
                                  [116.54, 146.83, 174.61], [110.0, 138.59, 164.81]]
        let fanfare: [[Double]] = [
            [293.66, 349.23, 440.0, 587.33], [523.25, 440.0, 349.23, 440.0],
            [261.63, 329.63, 392.0, 523.25], [466.16, 392.0, 329.63, 392.0],
            [233.08, 293.66, 349.23, 466.16], [440.0, 349.23, 293.66, 349.23],
            [220.0, 277.18, 329.63, 440.0], [392.0, 329.63, 277.18, 329.63]
        ]

        for (index, chord) in chords.enumerated() {
            let length = beat * 8
            for f in chord {
                add(Double(index) * length, length, 0.03) { t in
                    (tone(f, t) + 0.5 * tone(f * 1.004, t)) * pow(sin(.pi * t / length), 2)
                }
            }
        }
        for bar in 0..<bars {
            let root = roots[bar / 2]
            for b in 0..<4 {
                let t0 = Double(bar * 4 + b) * beat
                for half in 0..<2 {
                    add(t0 + Double(half) * beat / 2, beat * 0.45, 0.15) { t in
                        (tone(root, t) + 0.4 * tone(root * 2, t) + 0.2 * tone(root * 3, t)) * exp(-t * 7)
                    }
                }
                if b % 2 == 0 {
                    add(t0, 0.24, 0.32) { t in sweep(95, 42, t, 0.24) * exp(-t * 13) }
                } else {
                    drum(t0, 0.13)
                }
                let f = fanfare[bar][b]
                add(t0, beat * 0.95, 0.06) { t in
                    (tone(f, t) + 0.5 * tone(f * 2, t) + 0.33 * tone(f * 3, t) + 0.2 * tone(f * 4, t))
                        * min(1, t / 0.03) * exp(-t * 3.2)
                }
            }
            if bar % 2 == 1 {
                // Roulement de tambour pour relancer la phrase suivante.
                let t0 = Double(bar * 4 + 3) * beat
                for k in 1..<4 { drum(t0 + Double(k) * beat / 4, 0.09) }
            }
        }
        return pack(data, format: format)
    }
}
