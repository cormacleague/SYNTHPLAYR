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
