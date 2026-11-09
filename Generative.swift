import Foundation

func unit(_ value: Double) -> Double { min(1, max(0, value)) }

enum ChanceKind: String, CaseIterable, Identifiable, Codable {
    case uniform = "Uniform", weighted = "Weighted", bell = "Bell curve"
    case walk = "Random walk", bag = "Shuffle bag", markov = "Markov"
    var id: Self { self }
}

struct NoiseSettings: Codable {
    var kind = ChanceKind.walk
    var pitch = 0.5
    var rhythm = 0.3
    var velocity = 0.15
    var vibes = 0.3
    var outside = 0.0
    var spread = 0.35
    var center = 0.5
    var frozen = false
    var motif = [0, 2, 4, 1, 0, 3, 2, 1]
    var weights = [4.0, 1, 2, 1, 3, 1, 2, 1]
}

struct ChanceState {
    var last = 0.5
    var bag: [Int] = []

    static func weighted(_ weights: [Double], random: inout PhraseRandom) -> Int {
        let total = weights.reduce(0) { $0 + max(0, $1) }
        guard total > 0 else { return Int.random(in: 0..<max(1, weights.count), using: &random) }
        var point = Double.random(in: 0..<total, using: &random)
        for (index, weight) in weights.enumerated() {
            point -= max(0, weight)
            if point < 0 { return index }
        }
        return max(0, weights.count - 1)
    }

    mutating func pick(count: Int, settings: NoiseSettings, random: inout PhraseRandom) -> Int {
        guard count > 1 else { return 0 }
        let value: Double
        switch settings.kind {
        case .uniform:
            value = Double.random(in: 0...1, using: &random)
        case .weighted:
            return Self.weighted((0..<count).map { settings.weights[$0 % 8] }, random: &random)
        case .bell:
            let average = (0..<6).reduce(0.0) { sum, _ in sum + Double.random(in: 0...1, using: &random) } / 6
            value = unit(settings.center + (average - 0.5) * 2 * settings.spread)
        case .walk:
            value = unit(last + Double.random(in: -1...1, using: &random) * settings.spread)
        case .bag:
            if bag.isEmpty || bag.contains(where: { $0 >= count }) { bag = Array(0..<count).shuffled(using: &random) }
            return bag.removeLast()
        case .markov:
            // A local transition matrix: stay, move one degree, or make a rare leap.
            let weights = (0..<count).map { index -> Double in
                let distance = abs(Double(index) / Double(count - 1) - last)
                return distance < 0.01 ? 3 : exp(-distance / max(0.03, settings.spread)) * 5
            }
            let index = Self.weighted(weights, random: &random)
            last = Double(index) / Double(count - 1)
            return index
        }
        last = value
        return min(count - 1, Int((value * Double(count - 1)).rounded()))
    }
}

enum MotionShape: String, CaseIterable, Identifiable, Codable {
    case sine = "Sine", triangle = "Triangle", ramp = "Ramp", square = "Square"
    case stepped = "Stepped random", smooth = "Smooth random", envelope = "Hit envelope"
    var id: Self { self }
}

enum MotionTargetKind: String, CaseIterable, Identifiable, Codable {
    case vibe = "Vibes control", density = "Hit chance", gate = "Gate", pitch = "Pitch position"
    case chaos = "Randomness", velocity = "Velocity"
    case coinBias = "Heads probability", chordBias = "Chord-tone probability"
    case tone = "Internal brightness", attack = "Internal attack", decay = "Internal decay"
    case release = "Internal release", level = "Internal level", noise = "Internal noise mix"
    case duty = "Internal pulse width"
    case mixLevel = "Mixer level", pan = "Mixer pan", lowpass = "Low-pass cutoff", highpass = "High-pass cutoff"
    case drive = "Drive", reverb = "Reverb mix", delay = "Delay mix", flange = "Flanger mix", crush = "Crusher mix"
    case granular = "Granular mix", grainSize = "Grain size", grainPitch = "Grain pitch", grainPosition = "Grain position"
    var id: Self { self }
}

struct MotionTarget: Identifiable, Codable {
    var id = UUID()
    var enabled = true
    var trackID: UUID
    var kind = MotionTargetKind.density
    var cc: UInt8 = 1
    var profile = Profile.matriarch
    var minimum = 0.2
    var maximum = 0.8
    var depth = 1.0
    var inverted = false
    func map(_ input: Double) -> Double {
        let low = min(minimum, maximum), high = max(minimum, maximum)
        let value = inverted ? 1 - input : input
        return unit((low + high) / 2 + (unit(value) - 0.5) * (high - low) * depth)
    }
}

struct MotionWave: Identifiable, Codable {
    var id = UUID()
    var enabled = true
    var shape = MotionShape.sine
    var sync = true
    var beats = 8.0
    var hz = 0.2
    var phase = 0.0
    var slope = 0.5
    var smoothing = 0.1
    var trigger: UUID? = nil
    var seed: UInt64 = 1
    var targets: [MotionTarget] = []
    var followsBlur: Bool? = nil

    func cycle(seconds: Double, bpm: Double) -> Double { seconds * (sync ? bpm / 60 / beats : hz) }
    func raw(cycle: Double) -> Double {
        let c = max(0, cycle) + phase
        let p = c - floor(c)
        let knee = min(0.98, max(0.02, slope))
        let bent = p < knee ? p / knee * 0.5 : 0.5 + (p - knee) / (1 - knee) * 0.5
        switch shape {
        case .sine: return (1 - cos(bent * 2 * .pi)) / 2
        case .triangle: return p < knee ? p / knee : (1 - p) / (1 - knee)
        case .ramp: return pow(p, pow(8, (slope - 0.5) * 2))
        case .square: return p < knee ? 1 : 0
        case .envelope:
            guard cycle < 1 else { return 0 }
            return cycle < knee ? cycle / knee : max(0, (1 - cycle) / (1 - knee))
        case .stepped, .smooth:
            let index = UInt64(max(0, floor(c)))
            var a = PhraseRandom(state: seed &+ index)
            var b = PhraseRandom(state: seed &+ index &+ 1)
            let left = Double.random(in: 0...1, using: &a)
            let right = Double.random(in: 0...1, using: &b)
            return shape == .stepped ? left : left + (right - left) * p * p * (3 - 2 * p)
        }
    }
}

struct MotionRuntime {
    var resetAt = 0.0
    var value: Double? = nil
    var lastTime = 0.0
    mutating func sample(_ wave: MotionWave, elapsed: Double, bpm: Double) -> Double {
        let raw = wave.raw(cycle: wave.cycle(seconds: max(0, elapsed - resetAt), bpm: bpm))
        let delta = max(0, elapsed - lastTime)
        let blend = wave.smoothing <= 0 ? 1 : 1 - exp(-delta / (wave.smoothing * 2))
        let result = value.map { $0 + (raw - $0) * blend } ?? raw
        value = result
        lastTime = elapsed
        return result
    }
}

// Deliberately small, maqam-inspired pitch collections, not complete maqam/seyir models.
// Keep the original raw values and storage keys for 0.8.6 session compatibility.
enum DanceFamily: String, CaseIterable, Codable {
    case off, acid, modalDance = "modal dance", modalDrone = "modal drone"
    case whimsy = "cosmic whimsy", aquatic = "aquatic dream", jungle = "jungle clockwork", lullaby = "starlit lullaby"
    var modal: Bool { self == .modalDance || self == .modalDrone || self == .acid }
    var defaultScale: Scale {
        switch self {
        case .whimsy: .wholeTone
        case .aquatic: .dorian
        case .jungle: .mixolydian
        case .lullaby: .majorPentatonic
        default: .minor
        }
    }
    func rhythm(_ style: DanceStyle) -> [Int] {
        switch self {
        case .acid: [3,1,0,1,2,0,1,1,3,0,1,0,2,1,0,1]
        case .modalDance: style.rhythm
        case .modalDrone: [3] + Array(repeating:0,count:63)
        case .whimsy: [3,0,1,0,0,2,1,0,3,0,0,1,2,1,0,0]
        case .aquatic: [3,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,2,0,0,0,0,0,0,0]
        case .jungle: [3,0,1,2,0,0,2,0,1,0,2,0,3,0,1,0]
        case .lullaby: [3,0,0,0,1,0,0,0,2,0,0,0,1,0,0,0,3,0,0,0,1,0,0,0]
        case .off: [0]
        }
    }
    func motif(_ style: DanceStyle) -> [Int] {
        switch self {
        case .acid: [0,0,4,0,2,0,6,4]
        case .modalDance: style.motif
        case .modalDrone: [0,4,0,3]
        case .whimsy: [0,3,1,5,2,4,1,0]
        case .aquatic: [0,2,4,5,4,2,1,0]
        case .jungle: [0,4,1,4,2,5,1,3]
        case .lullaby: [0,1,2,4,3,2,1,0]
        case .off: [0]
        }
    }
    var description: String {
        switch self {
        case .off: "use the track's regular sequence"
        case .acid: "repeating bass cells, rests, accents and bend slides"
        case .modalDance: "ornamental modal leads with distinct regional rhythm sketches"
        case .modalDrone: "long tonic pedals, sparse color notes and slow breathing phrases"
        case .whimsy: "odd little questions, whole-tone color and octave answers"
        case .aquatic: "slow arches, open space and gently overlapping layers across tracks"
        case .jungle: "interlocking syncopation, mallet-like ostinatos and playful pickups"
        case .lullaby: "pentatonic music-box phrases in a lilting six-beat cycle"
        }
    }
}
enum DanceStyle: String, CaseIterable, Codable {
    case gulf = "gulf mizmar-inspired", kurdish = "kurdish zurna-inspired", levant = "levantine dabke"
    case electronic = "electronic dabke", crossover = "afro house / middle eastern"
    var rhythm: [Int] {
        switch self {
        case .gulf: [3,0,1,0,2,1,0,1,3,0,1,2]
        case .kurdish: [3,1,0,2,1,0,3,1,2,0,1,1,3,0]
        case .levant: [3,0,1,1,2,0,1,0,3,1,0,2,1,0,1,0]
        case .electronic: [3,1,1,0,2,1,1,1,3,1,0,1,2,1,1,1]
        case .crossover: [3,0,0,1,2,0,1,0,3,0,1,0,2,1,0,1]
        }
    }
    var motif: [Int] {
        switch self {
        case .gulf: [0,1,0,3,2,1,0,0]
        case .kurdish: [4,4,3,2,3,1,2,0]
        case .levant: [0,2,3,2,1,1,0,0]
        case .electronic: [0,0,4,3,2,3,1,0]
        case .crossover: [0,4,2,4,0,3,2,1]
        }
    }
}
enum MaqamColor: String, CaseIterable, Codable {
    case hijaz, bayati, rast, kurd
    var semitones: [Int] {
        switch self {
        case .hijaz: [0,1,4,5,7,8,10]
        case .bayati: [0,2,3,5,7,8,10]
        case .rast: [0,2,4,5,7,9,11]
        case .kurd: [0,1,3,5,7,8,10]
        }
    }
    func cents(_ degree: Int) -> Double {
        switch self {
        case .bayati: degree == 1 ? -50 : 0
        case .rast: [2,6].contains(degree) ? -50 : 0
        default: 0
        }
    }
}
enum DancePart: String, CaseIterable, Codable { case lead, response, heterophony, drone, ostinato, percussion }
struct DanceSettings: Codable, Equatable {
    var family = DanceFamily.off
    var collection: Scale? = nil
    var fifth: Bool? = nil
    var style = DanceStyle.levant
    var mode = MaqamColor.hijaz
    var part = DancePart.lead
    var ornament = 0.4
    var complexity = 0.5
    var intensity = 0.5
    var bend = 0.25
    var microtonal = false
    var bendReady = false
    var response = 0.5
    var phrase = 4 // cycles
    var drone = 0.7
    var variation = 0.3
    var accent = 0.6
    var slide = 0.3
    var bendRange = 2 // must match receiver; never send unsolicited RPN configuration
    var values: [Double] { [ornament,complexity,intensity,bend,response,drone,variation,accent,slide] }
}
struct DanceEvent {
    var beat: Double
    var note: Int? = nil
    var velocity = 88
    var bend = 0.0 // semitones
    var release = false
}
struct DanceRuntime {
    var settings = DanceSettings()
    var root = 0
    var nextStep = 0
    var events: [DanceEvent] = []
    var random = PhraseRandom()
}
