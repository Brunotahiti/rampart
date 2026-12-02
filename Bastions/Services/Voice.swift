import Foundation

/// Répliques en charabia des créatures. Aucun mot réel : seulement des syllabes, des hauteurs
/// et des glissements qui disent l'émotion.
enum VoiceLine: CaseIterable {
    case bricoloScream, bricoloLaugh, bricoloOuch, bricoloTadaa, bricoloNope, bricoloSob,
         bricoloPhew, bricoloSnore, bricoloSong
    case ronchonScream, ronchonLaugh, ronchonOuch, ronchonWhee, ronchonGrumble

    var faction: Faction {
        switch self {
        case .bricoloScream, .bricoloLaugh, .bricoloOuch, .bricoloTadaa, .bricoloNope, .bricoloSob,
             .bricoloPhew, .bricoloSnore, .bricoloSong:
            return .bricolo
        case .ronchonScream, .ronchonLaugh, .ronchonOuch, .ronchonWhee, .ronchonGrumble:
            return .ronchon
        }
    }
}

/// Point d'entrée unique des voix : pour passer un jour à des voix enregistrées, seul
/// `AudioManager.play(_: VoiceLine)` changera.
enum Voice {
    static func play(_ line: VoiceLine) {
        AudioManager.shared.play(line)
    }
}

/// Synthèse des voix, sans dépendance audio : renvoie des échantillons à 44,1 kHz.
enum VoiceSynth {
    static let rate = 44_100.0
    static let variants = 3

    enum Vowel {
        case a, e, i, o, u

        /// Poids des harmoniques 1 à 6 : une approximation des formants de chaque voyelle.
        var harmonics: [Double] {
            switch self {
            case .i: return [0.5, 0.3, 0.8, 1.0, 0.6, 0.3]
            case .e: return [0.6, 0.7, 0.9, 0.5, 0.3, 0.15]
            case .a: return [0.7, 1.0, 0.8, 0.4, 0.2, 0.1]
            case .o: return [1.0, 0.8, 0.35, 0.15, 0.08, 0.04]
            case .u: return [1.0, 0.4, 0.12, 0.05, 0.02, 0.01]
            }
        }
    }

    struct Syllable {
        /// Attaque : p, t, k, b, d, g (claquement), f, s, h (souffle), n, m, l, w (nasale douce),
        /// r (roulé), ou rien.
        var consonant: Character?
        var vowel: Vowel
        /// Hauteur relative à la voix de base du camp.
        var pitch: Double
        /// Rapport entre la hauteur de fin et celle de début.
        var glide = 1.0
        var length = 0.11
        var gap = 0.035
        var tremolo = false
        var fade = false
        var rough = false
        /// Petit claquement final (le « k » de « nak »).
        var click = false
    }

    static func base(_ faction: Faction) -> Double {
        faction == .bricolo ? 560 : 320
    }

    private static func s(_ c: Character?, _ v: Vowel, _ pitch: Double, glide: Double = 1, length: Double = 0.11,
                          gap: Double = 0.035, tremolo: Bool = false, fade: Bool = false, rough: Bool = false,
                          click: Bool = false) -> Syllable {
        Syllable(consonant: c, vowel: v, pitch: pitch, glide: glide, length: length, gap: gap,
                 tremolo: tremolo, fade: fade, rough: rough, click: click)
    }

    static func script(_ line: VoiceLine) -> [Syllable] {
        switch line {
        case .bricoloScream:
            return [s("w", .a, 1.3, length: 0.1, gap: 0), s(nil, .a, 1.45, length: 0.1, gap: 0),
                    s(nil, .a, 1.6, glide: 1.15, length: 0.38, tremolo: true)]
        case .bricoloLaugh:
            return [1.5, 1.42, 1.34, 1.26, 1.2].map { s("h", .i, $0, length: 0.075, gap: 0.045) }
        case .bricoloOuch:
            return [s(nil, .u, 1.1, length: 0.06, gap: 0), s("l", .i, 1.7, glide: 0.65, length: 0.26)]
        case .bricoloTadaa:
            return [s("t", .a, 1.0, length: 0.1, gap: 0.04), s("d", .a, 1.335, glide: 1.03, length: 0.4, tremolo: true)]
        case .bricoloNope:
            return [s("n", .a, 1.2, length: 0.09), s("n", .a, 1.0, length: 0.09), s("n", .a, 1.2, glide: 0.9, length: 0.12)]
        case .bricoloSob:
            return [s("b", .u, 1.0, glide: 0.8, length: 0.32, gap: 0.06, tremolo: true),
                    s("h", .u, 0.95, glide: 0.75, length: 0.32, gap: 0.06, tremolo: true),
                    s("h", .u, 0.9, glide: 0.6, length: 0.5, tremolo: true, fade: true)]
        case .bricoloPhew:
            return [s("f", .u, 1.15, glide: 0.65, length: 0.38, fade: true)]
        case .bricoloSnore:
            return [s("k", .o, 0.32, glide: 0.9, length: 0.55, gap: 0.08, rough: true),
                    s("f", .i, 2.1, glide: 0.75, length: 0.3, fade: true)]
        case .bricoloSong:
            // Petite comptine en do majeur : « la-la-pi-to, la-la-bo-dou ».
            let notes: [(Character, Vowel, Double, Double)] = [
                ("l", .a, 1.0, 0.2), ("l", .a, 1.125, 0.2), ("p", .i, 1.25, 0.2), ("t", .o, 1.5, 0.32),
                ("l", .a, 1.25, 0.16), ("l", .a, 1.5, 0.16), ("b", .o, 1.68, 0.22), ("d", .u, 2.0, 0.6),
            ]
            return notes.enumerated().map { index, n in
                s(n.0, n.1, n.2, length: n.3, gap: 0.04, tremolo: index == notes.count - 1)
            }
        case .ronchonScream:
            return [s("w", .a, 1.2, length: 0.12, gap: 0), s(nil, .a, 1.4, glide: 1.3, length: 0.42, tremolo: true)]
        case .ronchonLaugh:
            return [1.1, 1.15, 1.22].map { s("n", .a, $0, length: 0.08, gap: 0.06, click: true) }
        case .ronchonOuch:
            return [s("g", .a, 1.3, glide: 0.7, length: 0.25)]
        case .ronchonWhee:
            return [s("w", .i, 2.0, glide: 0.4, length: 1.1, fade: true)]
        case .ronchonGrumble:
            return [s("g", .u, 0.9, length: 0.1, rough: true), s("b", .a, 1.0, glide: 0.85, length: 0.12),
                    s("n", .a, 0.95, length: 0.08, click: true), s("g", .u, 0.85, glide: 0.8, length: 0.16, rough: true)]
        }
    }

    /// Générateur déterministe : une même variante sonne toujours pareil.
    private struct Noise {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 33) / Double(1 << 30) - 1
        }
    }

    static func samples(_ line: VoiceLine, variant: Int) -> [Float] {
        let lineIndex = VoiceLine.allCases.firstIndex(of: line) ?? 0
        var rng = Noise(state: UInt64(lineIndex * 31 + variant * 7 + 1))
        // Chaque variante décale un peu la hauteur et le rythme de toute la réplique.
        let pitchShift = variant == 0 ? 1 : 1 + rng.next() * 0.07
        let tempo = variant == 0 ? 1 : 1 + rng.next() * 0.1
        let syllables = script(line).map { syllable -> Syllable in
            var copy = syllable
            copy.pitch *= pitchShift * (1 + rng.next() * 0.025)
            copy.length *= tempo
            copy.gap *= tempo
            return copy
        }

        let f0 = base(line.faction)
        let total = syllables.reduce(0.05) { $0 + $1.length + $1.gap + ($1.consonant == nil ? 0 : 0.03) }
        var out = [Float](repeating: 0, count: Int(total * rate))
        var cursor = 0
        var low = 0.0

        for syllable in syllables {
            // Attaque consonantique.
            var lead = 0
            if let c = syllable.consonant {
                let burst: Double, amp: Double, smoothing: Double
                switch c {
                case "p", "t", "k", "b", "d", "g": (burst, amp, smoothing) = (0.012, 0.45, 0.5)
                case "f", "h": (burst, amp, smoothing) = (0.035, 0.25, 0.2)
                case "s": (burst, amp, smoothing) = (0.04, 0.22, 0.9)
                default: (burst, amp, smoothing) = (0, 0, 0)
                }
                let frames = Int(burst * rate)
                for i in 0..<frames where cursor + i < out.count {
                    low += (rng.next() - low) * smoothing
                    let env = 1 - Double(i) / Double(max(frames, 1))
                    out[cursor + i] += Float(low * amp * env)
                }
                lead = frames
            }

            // Partie voisée.
            let start = cursor + lead
            let frames = Int(syllable.length * rate)
            let weights = syllable.vowel.harmonics
            let nasal = VoiceSynth.Vowel.u.harmonics
            let soft = syllable.consonant.map { "nmlwr".contains($0) } ?? false
            let norm = weights.reduce(0, +)
            var phase = 0.0
            for i in 0..<frames where start + i < out.count {
                let t = Double(i) / rate
                let progress = t / syllable.length
                let f = f0 * syllable.pitch * pow(syllable.glide, progress) * (1 + 0.03 * sin(2 * .pi * 6 * t))
                phase += 2 * .pi * f / rate
                // Les consonnes douces commencent sur une couleur fermée puis s'ouvrent vers la voyelle.
                let blend = soft ? min(1, t / 0.03) : 1
                var value = 0.0
                for (k, w) in weights.enumerated() {
                    let weight = w * blend + nasal[k] * (1 - blend)
                    value += weight * sin(Double(k + 1) * phase)
                }
                value /= norm
                if syllable.rough || (syllable.consonant == "r" && t < 0.04) {
                    low += (rng.next() - low) * 0.3
                    value = value * (0.55 + 0.45 * abs(sin(2 * .pi * 28 * t))) + low * 0.5
                }
                var env = min(1, t / 0.01) * min(1, (syllable.length - t) / 0.06)
                if syllable.tremolo { env *= 0.72 + 0.28 * sin(2 * .pi * 9 * t) }
                if syllable.fade { env *= pow(1 - progress, 1.4) }
                out[start + i] += Float(value * env * 0.55)
            }
            cursor = start + frames

            if syllable.click {
                let clickFrames = Int(0.01 * rate)
                for i in 0..<clickFrames where cursor + i < out.count {
                    low += (rng.next() - low) * 0.6
                    out[cursor + i] += Float(low * 0.35 * (1 - Double(i) / Double(clickFrames)))
                }
                cursor += clickFrames
            }
            cursor += Int(syllable.gap * rate)
        }

        let peak = out.reduce(Float(0)) { max($0, abs($1)) }
        if peak > 0 {
            let gain = 0.8 / peak
            for i in out.indices { out[i] *= gain }
        }
        // Rampes de 4 ms aux deux bouts pour éviter les clics.
        let ramp = min(Int(0.004 * rate), out.count / 2)
        for i in 0..<ramp {
            let k = Float(i) / Float(ramp)
            out[i] *= k
            out[out.count - 1 - i] *= k
        }
        return out
    }
}
