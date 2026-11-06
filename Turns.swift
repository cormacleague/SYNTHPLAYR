import Foundation

/// Monotonic musical time, advanced only on the scheduling queue. A changed master-ring
/// length takes effect at the next turn boundary, never rewinding the turn number.
struct MusicalClock {
    var bpm = 108.0
    private(set) var beats = 0.0
    private(set) var turns = 0
    private var last: Double?
    private var turnStart = 0.0
    private(set) var beatsPerTurn = 4.0
    private var pendingLength: Double?

    mutating func reset(at time: Double, bpm: Double, length: Double) {
        self = MusicalClock()
        self.bpm = bpm
        last = time
        beatsPerTurn = max(0.25, length)
    }
    mutating func advance(_ now: Double) {
        guard let last else { self.last = now; return }
        guard now >= last else { return }
        beats += (now - last) * bpm / 60
        self.last = now
        if beats + 0.0000001 >= turnStart + beatsPerTurn {
            turnStart += beatsPerTurn
            turns += 1
            if let pendingLength { beatsPerTurn = pendingLength; self.pendingLength = nil }
            let extra = max(0, Int(floor((beats - turnStart + 0.0000001) / beatsPerTurn)))
            turns += extra
            turnStart += Double(extra) * beatsPerTurn
        }
    }
    mutating func configure(bpm: Double, length: Double, at now: Double) {
        advance(now)
        self.bpm = min(200, max(35, bpm))
        let length = max(0.25, length)
        if abs(length - beatsPerTurn) > 0.000001 { pendingLength = length }
        else { pendingLength = nil }
    }
}

enum TurnAction: String, CaseIterable, Identifiable, Codable {
    case rotate = "rotate rhythm", motif = "roll motif", density = "set hit chance"
    case chaos = "set randomness", scale = "select scale", wavePhase = "shift wave phase"
    case mixLevel = "mixer level", pan = "mixer pan", lowpass = "low-pass cutoff", highpass = "high-pass cutoff"
    case drive = "drive", reverb = "reverb mix", delay = "delay mix", flange = "flanger mix", crush = "crusher mix"
    case granular = "granular mix", grainSize = "grain size", grainPitch = "grain pitch", grainPosition = "grain position"
    var mixTarget: MotionTargetKind? {
        switch self {
        case .mixLevel:return .mixLevel;case .pan:return .pan;case .lowpass:return .lowpass;case .highpass:return .highpass
        case .drive:return .drive;case .reverb:return .reverb;case .delay:return .delay;case .flange:return .flange;case .crush:return .crush
        case .granular:return .granular;case .grainSize:return .grainSize;case .grainPitch:return .grainPitch;case .grainPosition:return .grainPosition
        default:return nil
        }
    }
    case musicalDice = "musical dice"
    var isDice: Bool { self == .rollDice || self == .rollScale || self == .musicalDice }
    case advanceChord = "advance chord", rollDice = "roll dice", rollScale = "roll scale"
    var id: Self { self }
}

struct TurnEvent: Identifiable, Codable {
    var id = UUID()
    var enabled = true
    var every = 4
    var offset = 0
    var target: UUID? = nil
    var action = TurnAction.rotate
    var amount = 0.5
    var probability = 1.0
    var scale = Scale.minor
    var diceSides = 6
    var dieScales = Array(Scale.allCases.prefix(6)) + Array(repeating: Scale.minor, count: 14)
    func due(_ turn: Int) -> Bool {
        turn > 0 && every > 0 && turn >= offset && (turn - offset) % every == 0
    }
}
