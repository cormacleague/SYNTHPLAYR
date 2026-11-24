import Foundation

enum ModuleKind: String, CaseIterable, Identifiable, Codable {
    case rhythm = "Rhythm Rings", chords = "Chord Journey", ambient = "Ambient Waves"
    case acid = "Acid Bass", melody = "Melody & Ornament", response = "Call & Response"
    var id: Self { self }
    var sound: InternalSound {
        switch self {
        case .rhythm: .fmBell
        case .chords: .keys
        case .ambient: .pad
        case .acid: .consoleBass
        case .melody: .chipLead
        case .response: .pluck
        }
    }
    var harmonic: Bool { self == .chords || self == .ambient }
    var dance: DanceFamily {
        switch self {
        case .acid: .acid
        case .melody, .response: .modalDance
        default: .off
        }
    }
}

enum ModuleParameter: String, CaseIterable, Identifiable, Codable {
    case pulses = "Pulses", rotation = "Rotation", steps = "Steps", pitch = "Pitch"
    case pace = "Pace", harmony = "Harmony", register = "Register", voices = "Voices"
    case articulation = "Articulation", variation = "Variation", style = "Style"
    var id: Self { self }
}
enum ModuleChange: String, CaseIterable, Identifiable {
    case dice = "Dice", mutate = "Mutate", regenerate = "Regenerate"
    var id: Self { self }
}

struct ModuleOutput: Identifiable, Codable, Equatable {
    var id = UUID()
    var software = true
    var sound: InternalSound
    var endpoint: UInt32 = 0
    var uniqueID: Int32?
    var channel = 1
    var profile = Profile.software
    var voice = 0 // 0 mirrors the full part; 1–4 select a single harmonic voice.
    var lane = 0
    var answer = false
    var bendReady = false

    func hardwareEndpoint(in available: [Destination]) -> UInt32? {
        guard let uniqueID else { return available.first { $0.id == endpoint }?.id }
        let matches = available.filter { $0.uniqueID == uniqueID }
        return matches.count == 1 ? matches[0].id : nil
    }
}

struct RhythmLane: Codable, Equatable {
    var ring = Ring(steps: 16, hits: 5, rotation: 0)
    var overrides: [Int: Bool] = [:]
    var note = 60

    var mask: [Bool] { (0..<ring.steps).map { overrides[$0] ?? ring.contains($0) } }

    mutating func rotate(to next: Int) {
        let delta = next - ring.rotation
        overrides = Dictionary(uniqueKeysWithValues: overrides.map {
            (($0.key + delta + ring.steps) % ring.steps, $0.value)
        })
        ring.rotation = next
    }

    mutating func resize(to steps: Int, preservingHits: Bool, preservingRotation: Bool) {
        ring.steps = steps
        if !preservingHits { ring.hits = min(steps, ring.hits) }
        if !preservingRotation { ring.rotation %= steps }
        overrides = overrides.filter { $0.key < steps }
    }
}

struct InstrumentModule: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: ModuleKind
    var muted = false
    var solo = false
    var outputs: [ModuleOutput]
    var lanes: [RhythmLane] = []
    var pace: Double
    var articulation = 0.65
    var variation = 0.25
    var style = 0
    var register = 0
    var voiceCount = 4
    var degrees = [0, 5, 2, 4]
    var inversions = [0, 0, 0, 0]
    var chordLocks: Set<Int> = []
    var locks: Set<ModuleParameter> = []
    var seed = UInt64.random(in: UInt64.min...UInt64.max)

    init(_ kind: ModuleKind) {
        self.kind = kind
        outputs = [ModuleOutput(sound: kind.sound)]
        if kind == .response { outputs.append(ModuleOutput(sound: .fmBell, answer: true)) }
        pace = kind == .ambient ? 8 : kind == .chords ? 4 : 0.25
        if kind == .ambient { degrees = [0, 3, 5, 0]; articulation = 0.9 }
        if kind == .rhythm {
            articulation = 0.4
            lanes = [
                RhythmLane(ring: Ring(steps: 16, hits: 4, rotation: 0), note: 36),
                RhythmLane(ring: Ring(steps: 16, hits: 2, rotation: 4), note: 38),
                RhythmLane(ring: Ring(steps: 16, hits: 7, rotation: 2), note: 42)
            ]
            outputs = [ModuleOutput(sound: .kick), ModuleOutput(sound: .snare, lane: 1), ModuleOutput(sound: .hat, lane: 2)]
        }
    }

    var parameters: [ModuleParameter] {
        switch kind {
        case .rhythm: [.pulses, .rotation, .steps, .pitch, .pace, .articulation]
        case .chords, .ambient: [.harmony, .register, .voices, .pace, .articulation]
        case .acid: [.variation, .articulation, .register]
        case .melody, .response: [.style, .variation, .articulation, .register]
        }
    }

    func voicings(root: Int, scale: Scale) -> [[Int]] {
        let pitches = scale.degrees
        var previous: [Int] = []
        return degrees.enumerated().map { index, degree in
            let offsets = [0, 2, 4, 6].map { interval in
                pitchClass(pitches[(degree + interval) % pitches.count] - pitches[degree % pitches.count])
            }
            let quality = ChordQuality.allCases.filter { $0.intervals.count == 4 }.min {
                Set($0.intervals).symmetricDifference(offsets).count < Set($1.intervals).symmetricDifference(offsets).count
            } ?? .minor7
            let chord = Chord(root: pitchClass(root + pitches[degree % pitches.count]), quality: quality)
            let notes = Voicing.notes(chord, low: 44 + register, high: 78 + register, count: voiceCount,
                                      inversion: inversions[index], style: .smooth, previous: previous)
            previous = notes
            return notes
        }
    }

    mutating func randomize<R: RandomNumberGenerator>(_ action: ModuleChange, lane index: Int = 0, using random: inout R) {
        var lane = kind == .rhythm ? lanes[index] : RhythmLane()
        let ring = lane.ring
        let keepHits = action != .regenerate || locks.contains(.pulses)
        let keepRotation = action != .regenerate || locks.contains(.rotation)
        let minimumSteps = max(2, keepHits ? ring.hits : 0, keepRotation ? ring.rotation + 1 : 0)
        let choices = parameters.filter { !locks.contains($0)
            && ($0 != .harmony || chordLocks.count < degrees.count)
            && ($0 != .steps || minimumSteps < 32)
        }
        guard let decision = choices.randomElement(using: &random) else { return }
        let fields = action == .regenerate ? choices : [decision]
        func change(_ old: Int, _ range: ClosedRange<Int>) -> Int {
            let candidates = range.filter { $0 != old && (action != .mutate || abs($0 - old) == 1) }
            return candidates.randomElement(using: &random) ?? old
        }
        for field in fields {
            switch field {
            case .pulses:
                lane.ring.hits = change(lane.ring.hits, 0...lane.ring.steps)
                if action == .regenerate { lane.overrides = [:] }
            case .rotation: lane.rotate(to: change(lane.ring.rotation, 0...(lane.ring.steps - 1)))
            case .steps:
                lane.resize(to: change(lane.ring.steps, minimumSteps...32),
                            preservingHits: keepHits, preservingRotation: keepRotation)
            case .pitch: lane.note = change(lane.note, 24...96)
            case .pace:
                let values: [Double] = kind == .rhythm ? [0.25, 0.5, 1] : [1, 2, 4, 8, 16]
                pace = values[change(values.firstIndex(of: pace) ?? 0, 0...(values.count - 1))]
            case .harmony:
                let indices = degrees.indices.filter { !chordLocks.contains($0) }
                for index in action == .regenerate ? indices : Array(indices.shuffled(using: &random).prefix(1)) {
                    degrees[index] = change(degrees[index], 0...6)
                }
            case .register: register = change(register, -12...12)
            case .voices: voiceCount = change(voiceCount, 1...4)
            case .articulation: articulation = Double(change(Int((articulation * 20).rounded()), 1...19)) / 20
            case .variation: variation = Double(change(Int((variation * 20).rounded()), 0...20)) / 20
            case .style: style = change(style, 0...(DanceStyle.allCases.count - 1))
            }
        }
        if kind == .rhythm { lanes[index] = lane }
    }

    // The same score is copied to each destination. Route-specific limits are applied
    // after voicing so a split voice and a full chord use the same pitches.
    func program(for output: ModuleOutput, voicings: [[Int]]) -> ModuleProgram {
        let polyphonic = output.software || [.software, .matriarch].contains(output.profile)
        var program = ModuleProgram()
        program.seed = seed
        program.beats = pace
        program.gate = articulation
        if kind == .rhythm {
            let lane = lanes[output.lane]
            program.notes = lane.mask.map { $0 ? [lane.note] : [] }
        } else if kind.harmonic {
            program.notes = voicings.map {
                if output.voice > 0 { return Array($0.dropFirst(output.voice - 1).prefix(1)) }
                return Array($0.prefix(polyphonic ? 4 : 1))
            }
            program.tie = kind == .ambient && articulation >= 0.9
        } else {
            var dance = DanceSettings(family: kind.dance)
            dance.part = output.answer ? .response : .lead
            dance.response = kind == .response ? 1 : 0
            dance.phrase = 2
            dance.style = DanceStyle.allCases[style]
            dance.variation = variation
            dance.ornament = articulation
            dance.slide = articulation
            dance.bendReady = !output.software && output.bendReady
            program.dance = dance
        }
        if !output.software && output.profile == .phase8 {
            program.notes = program.notes.map { Array(Set($0.map { 36 + $0 % 8 })).sorted().prefix(1).map { $0 } }
        }
        return program
    }
}

extension Session {
    func addModule(_ kind: ModuleKind) {
        guard modules.count < 16 else { return }
        modules.append(InstrumentModule(kind))
    }

    func duplicateModule(_ id: UUID) {
        guard modules.count < 16, let index = modules.firstIndex(where: { $0.id == id }) else { return }
        var copy = modules[index]
        copy.id = UUID()
        copy.solo = false
        for i in copy.outputs.indices {
            copy.outputs[i].id = UUID()
            if !copy.outputs[i].software {
                copy.outputs[i].endpoint = 0
                copy.outputs[i].uniqueID = nil
            }
        }
        modules.insert(copy, at: index + 1)
    }

    func moveModule(_ id: UUID, by amount: Int) {
        guard let index = modules.firstIndex(where: { $0.id == id }),
              modules.indices.contains(index + amount) else { return }
        modules.swapAt(index, index + amount)
    }

    func moduleVoices(reserving reserved: [Voice], tracks: [Track], endpoints: [Destination], at now: Double)
        -> (voices: [Voice], owners: [Route: UUID], routes: [UUID: Route], issues: [UUID: String], soloActive: Bool) {
        var taken = Set(reserved.map(\.route))
        var slots = Set(tracks.map(\.previewChannel))
        var voices: [Voice] = []
        var owners: [Route: UUID] = [:]
        var routes: [UUID: Route] = [:]
        var issues: [UUID: String] = [:]
        let soloed = Set(modules.filter { $0.solo && !$0.muted }.flatMap(\.outputs).map(\.id))
        // Allocate existing software slots first, even when a module is reordered.
        let software = modules.flatMap(\.outputs).filter(\.software)
        var allocated: [UUID: UInt8] = [:]
        for output in software {
            guard let route = moduleRoutes[output.id], route.endpoint == PreviewSynth.endpoint,
                  slots.insert(route.channel).inserted else { continue }
            allocated[output.id] = route.channel
        }
        let hardwareOwners = Dictionary(uniqueKeysWithValues: moduleRoutes.compactMap { id, route -> (Route, UUID)? in
            guard route.endpoint != PreviewSynth.endpoint,
                  let output = modules.lazy.flatMap(\.outputs).first(where: { $0.id == id && !$0.software }),
                  output.hardwareEndpoint(in: endpoints) == route.endpoint,
                  output.channel == Int(route.channel) + 1 else { return nil }
            return (route, id)
        })
        let moduleIDs = Set(modules.map(\.id))
        moduleScores = moduleScores.filter { moduleIDs.contains($0.key) }
        for module in modules {
            var voicings: [[Int]] = []
            if module.kind.harmonic {
                let key = ModuleScoreKey(degrees: module.degrees, inversions: module.inversions, register: module.register,
                                         voices: module.voiceCount, root: root, scale: scale)
                if let cached = moduleScores[module.id], cached.key == key { voicings = cached.notes }
                else {
                    voicings = module.voicings(root: root, scale: scale)
                    moduleScores[module.id] = (key, voicings)
                }
            }
            for output in module.outputs {
                let route: Route
                let profile = output.software ? Profile.software : output.profile
                let notes = module.kind == .acid ? Array((36 + module.register)...(60 + module.register))
                    : Array((48 + module.register)...(84 + module.register))
                if output.software {
                    guard let slot = allocated[output.id] ?? (UInt8(0)..<16).first(where: { !slots.contains($0) }) else {
                        issues[output.id] = "All 16 software channels are allocated."
                        continue
                    }
                    slots.insert(slot)
                    route = Route(endpoint: PreviewSynth.endpoint, channel: slot)
                    if modulePatches[slot] != output.sound || moduleRoutes[output.id] != route {
                        preview.resetMix(channel: slot)
                        preview.configure(channel: slot, profile: .software, notes: notes, root: root, scale: scale)
                        preview.setSound(channel: slot, settings: InternalSettings(sound: output.sound), profile: .software)
                        modulePatches[slot] = output.sound
                    }
                    if running && !preview.start() {
                        issues[output.id] = "Software audio could not start."
                        continue
                    }
                } else {
                    guard let endpoint = output.hardwareEndpoint(in: endpoints) else {
                        issues[output.id] = "Choose an available MIDI output."
                        continue
                    }
                    route = Route(endpoint: endpoint, channel: UInt8(output.channel - 1))
                }
                guard hardwareOwners[route].map({ $0 == output.id }) ?? true, taken.insert(route).inserted else {
                    issues[output.id] = "This MIDI port and channel are already allocated."
                    continue
                }
                let pitchPool = profile == .phase8 ? Array(36...43) : notes
                let program = module.program(for: output, voicings: voicings)
                voices.append(Voice(route: route, profile: profile, notes: pitchPool, density: 1, gate: program.gate,
                                    interval: 60 / bpm * program.beats, next: now,
                                    pitchRandom: PhraseRandom(state: module.seed),
                                    muted: module.muted,
                                    moduleProgram: program))
                owners[route] = output.id
                routes[output.id] = route
            }
        }
        let soloActive = owners.values.contains(where: soloed.contains)
        for index in voices.indices {
            let route = voices[index].route
            if soloActive && owners[route].map(soloed.contains) != true { voices[index].muted = true }
            if route.endpoint == PreviewSynth.endpoint {
                // resetMix clears the slot and sets its level to zero. Restore a
                // playable level for active outputs and silence muted release tails.
                var mix = TrackMix()
                if voices[index].muted { mix.level = 0 }
                preview.setMix(channel: route.channel, mix: mix)
            }
        }
        return (voices, owners, routes, issues, soloActive)
    }
}

struct ModuleScoreKey: Equatable {
    let degrees: [Int]
    let inversions: [Int]
    let register: Int
    let voices: Int
    let root: Int
    let scale: Scale
}
