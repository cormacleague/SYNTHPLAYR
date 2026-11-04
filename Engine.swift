import Foundation

enum Profile: String, CaseIterable, Identifiable {
    case matriarch = "Moog Matriarch"
    case sirin = "Moog Sirin"
    case phase8 = "Korg Phase8"
    var id: Self { self }
    var range: ClosedRange<Int> {
        switch self {
        case .matriarch: 48...72
        case .sirin: 36...60
        case .phase8: 36...43
        }
    }
    var panicCC: [UInt8] { self == .phase8 ? [123, 120] : [64, 123, 120] }
}

enum Scale: String, CaseIterable, Identifiable {
    case major, minor, dorian, mixolydian, pentatonic, chromatic
    case majorPentatonic, harmonicMinor, phrygian, blues, wholeTone
    case hirajoshi, inSen, hijaz, bhairav, todi
    var id: Self { self }
    var label: String {
        switch self {
        case .pentatonic: "Minor Pentatonic"
        case .majorPentatonic: "Major Pentatonic"
        case .harmonicMinor: "Harmonic Minor"
        case .wholeTone: "Whole Tone"
        case .hirajoshi: "Hirajōshi"
        case .inSen: "In Sen"
        case .hijaz: "Hijaz-inspired (12-TET)"
        case .bhairav: "Bhairav-inspired (12-TET)"
        case .todi: "Tōḍi-inspired (12-TET)"
        default: rawValue.capitalized
        }
    }
    var degrees: [Int] {
        switch self {
        case .major: [0, 2, 4, 5, 7, 9, 11]
        case .minor: [0, 2, 3, 5, 7, 8, 10]
        case .dorian: [0, 2, 3, 5, 7, 9, 10]
        case .mixolydian: [0, 2, 4, 5, 7, 9, 10]
        case .pentatonic: [0, 3, 5, 7, 10]
        case .majorPentatonic: [0, 2, 4, 7, 9]
        case .harmonicMinor: [0, 2, 3, 5, 7, 8, 11]
        case .phrygian: [0, 1, 3, 5, 7, 8, 10]
        case .blues: [0, 3, 5, 6, 7, 10]
        case .wholeTone: [0, 2, 4, 6, 8, 10]
        case .hirajoshi: [0, 2, 3, 7, 8]
        case .inSen: [0, 1, 5, 7, 10]
        case .hijaz: [0, 1, 4, 5, 7, 8, 10]
        case .bhairav: [0, 1, 4, 5, 7, 8, 11]
        case .todi: [0, 1, 3, 6, 7, 8, 11]
        case .chromatic: Array(0...11)
        }
    }
}

struct Ring: Equatable {
    var steps = 16
    var hits = 5
    var rotation = 0

    func contains(_ step: Int) -> Bool {
        let index = (step + steps - rotation) % steps
        return (index * hits) % steps < hits
    }
}

struct PhraseRandom: RandomNumberGenerator {
    var state: UInt64 = 1

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
}

struct Route: Hashable {
    let endpoint: UInt32
    let channel: UInt8 // MIDI wire channel, 0–15
}

struct Voice {
    let route: Route
    let profile: Profile
    let notes: [Int]
    var density: Double
    var gate: Double
    let interval: Double
    var next: Double
    var releaseAt = Double.infinity
    var previous: Int?
    var ring: Ring?
    var step = 0
    var random = PhraseRandom()
    var pitchRandom = PhraseRandom()
    var noise: NoiseSettings? = nil
    var chaos = 0.5
    var chance = ChanceState()
    var pitchPosition: Double? = nil
    var velocityPosition: Double? = nil

    static func pool(_ profile: Profile, transposed: Bool, low: Int, high: Int,
                     root: Int, scale: Scale) -> [Int] {
        if profile == .phase8 { return Array(transposed ? 60...67 : 36...43) }
        guard (0...127).contains(low), (low...127).contains(high) else { return [] }
        return (low...high).filter { scale.degrees.contains(($0 - root + 12) % 12) }
    }
}

struct NoteOnset: Equatable {
    let note: Int
    let time: Double
}

/// Per-route note state for meters and the wave background. Thread-safe: playback writes from
/// the main thread and the wave background reads from its render queue.
final class NoteActivity {
    private static let onsetsKept = 8
    private let lock = NSLock()
    private var held: Set<Route> = []
    private var released: [Route: Double] = [:]
    private var onsets: [Route: [NoteOnset]] = [:]

    func observe(_ route: Route, _ bytes: [UInt8], at now: Double) {
        guard bytes.count == 3 else { return }
        lock.lock()
        defer { lock.unlock() }
        switch bytes[0] & 0xF0 {
        case 0x90 where bytes[2] > 0: // Velocity 0 is a release, which Phase8 tracks rely on.
            held.insert(route)
            onsets[route, default: []].append(NoteOnset(note: Int(bytes[1]), time: now))
            if onsets[route]!.count > Self.onsetsKept { onsets[route]!.removeFirst() }
        case 0x80, 0x90:
            if held.remove(route) != nil { released[route] = now }
        default:
            break
        }
    }

    /// 1 while a note is held, then fades linearly to 0.
    func level(_ route: Route, at now: Double, fade: Double = 0.25) -> Double {
        lock.lock()
        defer { lock.unlock() }
        if held.contains(route) { return 1 }
        guard let time = released[route] else { return 0 }
        return max(0, 1 - (now - time) / fade)
    }

    /// The most recent note starts on `route`, oldest first.
    func recentOnsets(_ route: Route, limit: Int) -> [NoteOnset] {
        lock.lock()
        defer { lock.unlock() }
        return Array((onsets[route] ?? []).suffix(limit))
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        held.removeAll()
        released.removeAll()
        onsets.removeAll()
    }
}

final class Engine {
    typealias Send = (Route, [UInt8]) -> Bool
    private let send: Send
    private(set) var voices: [Voice] = []
    private var held: [Route: Int] = [:]
    private(set) var hits: [Route] = []
    private var used: [Route: Profile] = [:]

    init(send: @escaping Send) { self.send = send }

    func start(_ voices: [Voice]) -> Bool {
        guard self.voices.isEmpty, held.isEmpty, !voices.isEmpty,
              Set(voices.map(\.route)).count == voices.count else { return false }
        self.voices = voices
        used = Dictionary(uniqueKeysWithValues: voices.map { ($0.route, $0.profile) })
        return true
    }

    private func release(_ route: Route, note: Int) -> Bool {
        let status: UInt8 = used[route] == .phase8 ? 0x90 : 0x80
        guard send(route, [status | route.channel, UInt8(note), 0]) else { return false }
        held.removeValue(forKey: route)
        return true
    }

    func rotate(_ route: Route, to rotation: Int) {
        if let index = voices.firstIndex(where: { $0.route == route }) {
            voices[index].ring?.rotation = rotation
        }
    }

    func configure(_ route: Route, density: Double, gate: Double, noise: NoiseSettings, chaos: Double) {
        guard let index = voices.firstIndex(where: { $0.route == route }) else { return }
        voices[index].density = unit(density)
        voices[index].gate = min(0.95, max(0.05, gate))
        voices[index].noise = noise
        voices[index].chaos = unit(chaos)
        voices[index].pitchPosition = nil
        voices[index].velocityPosition = nil
    }

    func modulate(_ route: Route, kind: MotionTargetKind, value: Double) {
        guard let index = voices.firstIndex(where: { $0.route == route }) else { return }
        switch kind {
        case .density: voices[index].density = unit(value)
        case .gate: voices[index].gate = min(0.95, max(0.05, value))
        case .pitch: voices[index].pitchPosition = unit(value)
        case .chaos: voices[index].chaos = unit(value)
        case .velocity: voices[index].velocityPosition = unit(value)
        case .vibe, .tone, .attack, .decay, .release, .level, .noise: break
        }
    }

    func tick(_ now: Double) -> Bool {
        hits = []
        for index in voices.indices {
            var voice = voices[index]
            if let note = held[voice.route], now >= min(voice.releaseAt, voice.next) {
                guard release(voice.route, note: note) else { return false }
            }
            if now >= voice.next {
                let skipped = Int((now - voice.next) / voice.interval)
                voice.next += Double(skipped + 1) * voice.interval
                voice.step += skipped
                let hit = voice.ring?.contains(voice.step) ?? true
                voice.step += 1
                let randomHit = Double.random(in: 0..<1, using: &voice.random)
                let amount = voice.noise.map { $0.frozen ? 0 : $0.rhythm * voice.chaos } ?? 1
                let orderedHit = Double(((voice.step - 1) * 7) % 16) / 16
                let threshold = orderedHit * (1 - amount) + randomHit * amount
                if hit && threshold < voice.density {
                    var note: Int
                    var velocity = 88
                    if let settings = voice.noise {
                        let chaos = settings.frozen ? 0 : voice.chaos
                        let motifIndex = settings.motif[(voice.step - 1) % settings.motif.count] % voice.notes.count
                        let vary = Double.random(in: 0..<1, using: &voice.pitchRandom) < chaos * settings.pitch
                        let choice = vary ? voice.chance.pick(count: voice.notes.count, settings: settings,
                                                             random: &voice.pitchRandom) : motifIndex
                        let index = voice.pitchPosition.map { min(voice.notes.count - 1, Int(($0 * Double(voice.notes.count - 1)).rounded())) } ?? choice
                        note = voice.notes[index]
                        if voice.profile != .phase8 && Double.random(in: 0..<1, using: &voice.pitchRandom) < chaos * settings.outside {
                            note = Int.random(in: voice.notes.first!...voice.notes.last!, using: &voice.pitchRandom)
                        }
                        velocity += Int(Double.random(in: -38...38, using: &voice.random) * chaos * settings.velocity)
                    } else {
                        let nearby = voice.notes.filter { abs($0 - (voice.previous ?? $0)) <= 5 }
                        note = nearby.randomElement(using: &voice.pitchRandom) ?? voice.notes.randomElement(using: &voice.pitchRandom)!
                    }
                    if let position = voice.velocityPosition { velocity = 1 + Int(position * 126) }
                    // Retain the note even when delivery is uncertain.
                    held[voice.route] = note
                    guard send(voice.route, [0x90 | voice.route.channel, UInt8(note), UInt8(max(1, min(127, velocity)))])
                    else { return false }
                    hits.append(voice.route)
                    voice.previous = note
                    voice.releaseAt = now + voice.interval * voice.gate
                }
            }
            voices[index] = voice
        }
        return true
    }

    func stop(panic: Bool = false) -> Bool {
        voices.removeAll()
        var success = true
        for (route, note) in Array(held) {
            if !release(route, note: note) { success = false }
        }
        if panic {
            for (route, profile) in used {
                for control in profile.panicCC {
                    if !send(route, [0xB0 | route.channel, control, 0]) { success = false }
                }
            }
        }
        return success
    }

    // Called only after explicit user confirmation of a hardware reset.
    func clearSession() {
        voices.removeAll()
        held.removeAll()
        used.removeAll()
    }
}
