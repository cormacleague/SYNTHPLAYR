import Foundation

enum Profile: String, CaseIterable, Identifiable, Codable {
    case matriarch = "Moog Matriarch"
    case sirin = "Moog Sirin"
    case phase8 = "Korg Phase8"
    case software = "Software instrument"
    var id: Self { self }
    var range: ClosedRange<Int> {
        switch self {
        case .matriarch, .software: 48...72
        case .sirin: 36...60
        case .phase8: 36...43
        }
    }
    var panicCC: [UInt8] { self == .phase8 ? [123, 120] : [64, 123, 120] }
}

enum Scale: String, CaseIterable, Identifiable, Codable {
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

struct Ring: Equatable, Codable {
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

struct ModuleProgram: Equatable {
    var notes: [[Int]] = []
    var beats = 0.25
    var gate = 0.65
    var tie = false
    var seed: UInt64 = 1
    var dance: DanceSettings?
}

struct Voice {
    let route: Route
    let profile: Profile
    var notes: [Int]
    var density: Double
    var gate: Double
    var interval: Double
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
    var decisionRandom = PhraseRandom()
    var queuedDecision: NoteDecision? = nil
    var coinProbability: Double? = nil
    var harmonicBias: Double? = nil
    var muted = false
    var essenceMask: [Bool]? = nil
    var ensembleMask: [Bool]? = nil
    var ensembleBeat = 0.25
    var ensembleIndex: Int? = nil
    var swing = 0.0
    var velocityScale = 1.0

    var moduleProgram: ModuleProgram?
    var pendingModuleProgram: ModuleProgram?
    var moduleNextBeat: Double?
    var modulePosition: Int?
    var pendingModuleNotes: [Int]?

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
    private var held: [Route: Set<Int>] = [:]
    private var released: [Route: Double] = [:]
    private var onsets: [Route: [NoteOnset]] = [:]

    func observe(_ route: Route, _ bytes: [UInt8], at now: Double) {
        guard bytes.count == 3 else { return }
        lock.lock()
        defer { lock.unlock() }
        switch bytes[0] & 0xF0 {
        case 0x90 where bytes[2] > 0: // Velocity 0 is a release, which Phase8 tracks rely on.
            held[route, default: []].insert(Int(bytes[1]))
            onsets[route, default: []].append(NoteOnset(note: Int(bytes[1]), time: now))
            if onsets[route]!.count > Self.onsetsKept { onsets[route]!.removeFirst() }
        case 0x80, 0x90:
            if held[route]?.remove(Int(bytes[1])) != nil, held[route]?.isEmpty == true {
                held.removeValue(forKey: route)
                released[route] = now
            }
        default:
            break
        }
    }

    /// 1 while a note is held, then fades linearly to 0.
    func level(_ route: Route, at now: Double, fade: Double = 0.25) -> Double {
        lock.lock()
        defer { lock.unlock() }
        if held[route] != nil { return 1 }
        guard let time = released[route] else { return 0 }
        return max(0, 1 - (now - time) / fade)
    }

    func soundingNotes(_ route: Route) -> [Int] {
        lock.lock(); defer { lock.unlock() }
        return (held[route] ?? []).sorted()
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
    private var storedVoices: [Voice] = []
    private let stateLock = NSRecursiveLock()
    private let clockQueue = DispatchQueue(label: "synthplayr.midi.clock", qos: .userInteractive)
    private var clock: DispatchSourceTimer?
    private var clockFailed = false
    private var pendingHits: [Route] = []
    private var musicalClock = MusicalClock()
    var musicalTime: MusicalClock { stateLock.lock(); defer { stateLock.unlock() }; return musicalClock }
    func setClock(bpm: Double, turnLength: Double, at now: Double) {
        stateLock.lock(); defer { stateLock.unlock() }
        musicalClock.configure(bpm: bpm, length: turnLength, at: now)
    }
    func resetClock(bpm: Double, turnLength: Double, at now: Double) {
        stateLock.lock(); defer { stateLock.unlock() }
        musicalClock.reset(at: now, bpm: bpm, length: turnLength)
    }
    var voices: [Voice] { stateLock.lock(); defer { stateLock.unlock() }; return storedVoices }
    var failed: Bool { stateLock.lock(); defer { stateLock.unlock() }; return clockFailed }
    func takeHits() -> [Route] {
        stateLock.lock(); defer { stateLock.unlock() }
        let result = pendingHits; pendingHits = []; return result
    }
    func startClock() {
        stateLock.lock(); defer { stateLock.unlock() }
        guard clock == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: clockQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(4), leeway: .microseconds(500))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.stateLock.lock(); defer { self.stateLock.unlock() }
            guard !self.clockFailed else { return }
            if !self.tick(ProcessInfo.processInfo.systemUptime) { self.clockFailed = true }
        }
        clock = timer
        timer.resume()
    }
    deinit { clock?.cancel() }
    private var held: [Route: Set<Int>] = [:]
    private var decisionConfig = ChanceConfig()
    private var decisionRoutes: Set<Route> = []
    func installChance(_ config: ChanceConfig, routes: Set<Route>) {
        stateLock.lock(); defer { stateLock.unlock() }
        decisionConfig = config; decisionRoutes = routes
    }
    private var danceRequested: [Route: DanceSettings] = [:]
    private var danceStates: [Route: DanceRuntime] = [:]
    private var bent: Set<Route> = []
    private var danceRoot = 0
    func installDance(_ settings: [Route: DanceSettings], root: Int) {
        stateLock.lock(); defer { stateLock.unlock() }
        danceRequested = settings; danceRoot = root
    }
    private func centerBend(_ route: Route) -> Bool {
        guard bent.contains(route) else { return true }
        guard send(route, [0xE0 | route.channel, 0, 64]) else { return false }
        bent.remove(route); return true
    }
    private var harmony: HarmonyPlan?
    private var harmonyVoices: [Route: HarmonyVoiceData] = [:]

    func installHarmony(_ plan: HarmonyPlan?, configs: [Route: HarmonyVoiceConfig]) {
        // Build voicings on the caller's control thread, outside the scheduling lock.
        var data: [Route: HarmonyVoiceData] = [:]
        let profiles = Dictionary(uniqueKeysWithValues: voices.map { ($0.route,$0.profile) })
        if let plan {
            for (route, requested) in configs where requested.low <= requested.high {
                var config = requested
                let limit = route.endpoint == UInt32.max || profiles[route] == .matriarch || profiles[route] == .software ? 4 : 1
                config.maximumNotes = max(1,min(limit,config.maximumNotes))
                var previous: [Int] = []
                var voicings: [[Int]] = []
                for (index, chord) in plan.chords.enumerated() {
                    let notes = Voicing.notes(chord, low: config.low, high: config.high, count: config.maximumNotes,
                                              inversion: plan.settings.steps[index].inversion,
                                              style: plan.settings.style, previous: previous)
                    voicings.append(notes); previous = notes
                }
                let range = config.low...config.high
                data[route] = HarmonyVoiceData(config: config,
                    tones: plan.chords.map { chord in range.filter { chord.pitchClasses.contains($0 % 12) } },
                    roots: plan.chords.map { chord in range.filter { $0 % 12 == chord.root } }, voicings: voicings)
            }
        }
        stateLock.lock(); defer { stateLock.unlock() }
        harmony = plan; harmonyVoices = data
    }
    private(set) var hits: [Route] = []
    private var used: [Route: Profile] = [:]

    init(send: @escaping Send) { self.send = send }

    func start(_ voices: [Voice]) -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        guard self.storedVoices.isEmpty, held.isEmpty, !voices.isEmpty,
              Set(voices.map(\.route)).count == voices.count else { return false }
        clockFailed = false
        pendingHits = []
        self.storedVoices = voices
        used = Dictionary(uniqueKeysWithValues: voices.map { ($0.route, $0.profile) })
        return true
    }

    /// Change membership under the same lock as note scheduling. Survivors retain
    /// their clocks, random streams, queued decisions and held notes.
    func reconcile(_ requested: [Voice], replacing: Set<Route> = []) -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        guard !clockFailed, Set(requested.map(\.route)).count == requested.count else { return false }
        let wanted = Dictionary(uniqueKeysWithValues: requested.map { ($0.route, $0.profile) })
        let retiring = Set(storedVoices.filter {
            wanted[$0.route] != $0.profile || replacing.contains($0.route)
        }.map(\.route))
        // Remove schedulers before releasing; failed releases remain tracked for Panic.
        storedVoices.removeAll { retiring.contains($0.route) }
        pendingHits.removeAll { retiring.contains($0) }
        for route in retiring {
            for note in (held[route] ?? []).sorted() {
                if !release(route, note: note) { clockFailed = true; return false }
            }
            guard centerBend(route) else { clockFailed = true; return false }
            danceStates.removeValue(forKey: route)
            harmonyVoices.removeValue(forKey: route)
        }
        let updates = Dictionary(uniqueKeysWithValues: requested.compactMap { voice in
            voice.moduleProgram == nil ? nil : (voice.route, voice)
        })
        for index in storedVoices.indices {
            guard let update = updates[storedVoices[index].route] else { continue }
            let changed = storedVoices[index].moduleProgram != update.moduleProgram || storedVoices[index].notes != update.notes
            storedVoices[index].pendingModuleProgram = changed ? update.moduleProgram : nil
            storedVoices[index].pendingModuleNotes = changed ? update.notes : nil
            storedVoices[index].muted = update.muted
        }
        let survivors = Set(storedVoices.map(\.route))
        for voice in requested where !survivors.contains(voice.route) {
            used[voice.route] = voice.profile
            storedVoices.append(voice)
        }
        return true
    }

    private func tickModule(_ voice: inout Voice, program: ModuleProgram) -> Bool {
        let route = voice.route
        let beat = musicalClock.beats
        let epsilon = 0.000001
        var active = program
        let next = voice.moduleNextBeat ?? ceil(beat / active.beats - epsilon) * active.beats
        voice.moduleNextBeat = next
        if voice.muted || (!active.tie && beat >= voice.releaseAt) {
            for note in (held[route] ?? []).sorted() {
                guard release(route, note: note) else { return false }
            }
        }
        guard beat + epsilon >= next, !active.notes.isEmpty else { return true }
        var step = Int(floor((beat + epsilon) / active.beats))
        let cycle = active.notes.count
        let scheduled = Int((next / active.beats).rounded())
        if (step % cycle == 0 || step / cycle > scheduled / cycle), let pending = voice.pendingModuleProgram {
            active = pending
            voice.moduleProgram = pending
            voice.notes = voice.pendingModuleNotes ?? voice.notes
            voice.pendingModuleProgram = nil
            voice.pendingModuleNotes = nil
            let boundary = ceil(next / active.beats - epsilon) * active.beats
            if beat + epsilon < boundary {
                voice.moduleNextBeat = boundary
                // A tie switched off must expire even while waiting for the new grid.
                if !active.tie { voice.releaseAt = beat }
                return true
            }
            step = Int(floor((beat + epsilon) / active.beats))
        }
        let position = step % active.notes.count
        voice.modulePosition = position
        voice.moduleNextBeat = Double(step + 1) * active.beats
        guard !voice.muted else { return true }
        let sounding = Set(active.notes[position])
        let old = held[route] ?? []
        let retained = active.tie ? old.intersection(sounding) : []
        for note in old.subtracting(retained).sorted() {
            guard release(route, note: note) else { return false }
        }
        for note in sounding.subtracting(retained).sorted() {
            // Track the note before sending, including a partially delivered chord.
            held[route, default: []].insert(note)
            guard send(route, [0x90 | route.channel, UInt8(note), 88]) else { return false }
        }
        if !sounding.isEmpty {
            hits.append(route)
            if pendingHits.count < 512 { pendingHits.append(route) }
            voice.releaseAt = Double(step) * active.beats + active.beats * active.gate
        }
        return true
    }

    private func release(_ route: Route, note: Int) -> Bool {
        let status: UInt8 = used[route] == .phase8 ? 0x90 : 0x80
        guard send(route, [status | route.channel, UInt8(note), 0]) else { return false }
        held[route]?.remove(note)
        if held[route]?.isEmpty == true { held.removeValue(forKey: route) }
        return true
    }

    func rotate(_ route: Route, to rotation: Int) {
        stateLock.lock(); defer { stateLock.unlock() }
        if let index = storedVoices.firstIndex(where: { $0.route == route }) {
            storedVoices[index].ring?.rotation = rotation
        }
    }

    func configure(_ route: Route, density: Double, gate: Double, noise: NoiseSettings, chaos: Double, muted: Bool = false) {
        stateLock.lock(); defer { stateLock.unlock() }
        guard let index = storedVoices.firstIndex(where: { $0.route == route }) else { return }
        storedVoices[index].density = unit(density)
        storedVoices[index].muted = muted
        storedVoices[index].gate = min(0.95, max(0.05, gate))
        storedVoices[index].noise = noise
        storedVoices[index].chaos = unit(chaos)
        storedVoices[index].pitchPosition = nil
        storedVoices[index].velocityPosition = nil
        storedVoices[index].coinProbability = nil
        storedVoices[index].harmonicBias = nil
    }

    func updateMusical(_ route: Route, notes: [Int], interval: Double, ring: Ring?, now: Double) {
        stateLock.lock(); defer { stateLock.unlock() }
        guard interval > 0, let index = storedVoices.firstIndex(where: { $0.route == route }) else { return }
        var voice = storedVoices[index]
        if abs(interval - voice.interval) > 0.000001 {
            let remaining = max(0, min(1, (voice.next - now) / voice.interval))
            voice.next = now + remaining * interval
            voice.interval = interval
        }
        voice.notes = notes
        voice.ring = ring
        storedVoices[index] = voice
    }

    func expression(_ route: Route, mask: [Bool]?, beats: Double = 0.25, swing: Double = 0, velocity: Double = 1) {
        stateLock.lock();defer { stateLock.unlock() }
        guard let i=storedVoices.firstIndex(where: { $0.route == route }) else { return }
        if (storedVoices[i].ensembleMask == nil) != (mask == nil) || storedVoices[i].ensembleBeat != max(1.0/12.0,beats) { storedVoices[i].ensembleIndex=nil }
        storedVoices[i].ensembleMask=mask;storedVoices[i].ensembleBeat=max(1.0/12.0,beats)
        storedVoices[i].swing=unit(swing)*0.35;storedVoices[i].velocityScale=unit(velocity)
    }

    func modulate(_ route: Route, kind: MotionTargetKind, value: Double) {
        stateLock.lock(); defer { stateLock.unlock() }
        guard let index = storedVoices.firstIndex(where: { $0.route == route }) else { return }
        switch kind {
        case .density: storedVoices[index].density = unit(value)
        case .gate: storedVoices[index].gate = min(0.95, max(0.05, value))
        case .pitch: storedVoices[index].pitchPosition = unit(value)
        case .chaos: storedVoices[index].chaos = unit(value)
        case .velocity: storedVoices[index].velocityPosition = unit(value)
        case .coinBias: storedVoices[index].coinProbability = unit(value)
        case .chordBias: storedVoices[index].harmonicBias = unit(value)
        default: break
        }
    }

    func tick(_ now: Double) -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        musicalClock.advance(now)
        hits = []
        for index in storedVoices.indices {
            var voice = storedVoices[index]
            if let program = voice.moduleProgram {
                if let dance = program.dance {
                    let cycle = dance.family.rhythm(dance.style).count
                    let step = Int(floor(musicalClock.beats * 4 + 0.000001))
                    if voice.step <= step, step % cycle == 0, let pending = voice.pendingModuleProgram {
                        voice.moduleProgram = pending
                        voice.notes = voice.pendingModuleNotes ?? voice.notes
                        voice.pendingModuleProgram = nil
                        voice.pendingModuleNotes = nil
                    }
                    guard tickDance(&voice, requested: voice.moduleProgram?.dance ?? dance, now: now) else { return false }
                } else {
                    guard tickModule(&voice, program: program) else { return false }
                }
                storedVoices[index] = voice
                continue
            }
            let requested = danceRequested[voice.route] ?? DanceSettings()
            if requested.family != .off || danceStates[voice.route] != nil {
                guard tickDance(&voice, requested: requested, now: now) else { return false }
                storedVoices[index] = voice
                if requested.family != .off || danceStates[voice.route] != nil { continue }
            }
            if voice.ensembleMask != nil {
                if voice.ensembleIndex == nil { voice.ensembleIndex=max(0,Int(ceil(musicalClock.beats/voice.ensembleBeat-0.000001))) }
                let i=voice.ensembleIndex!
                let beat=(Double(i)+(i%2 == 1 ? voice.swing : 0))*voice.ensembleBeat
                voice.next=now+(beat-musicalClock.beats)*60/musicalClock.bpm
            }
            let chanceActive = decisionConfig.enabled && decisionRoutes.contains(voice.route) && voice.noise?.frozen != true
            var noteChance = decisionConfig
            if let override = voice.coinProbability { noteChance.headsProbability = override }
            if chanceActive && voice.queuedDecision == nil { voice.queuedDecision = noteChance.decide(random: &voice.decisionRandom) }
            let decision = chanceActive ? voice.queuedDecision ?? NoteDecision() : NoteDecision()
            let chordRole = harmony != nil && harmonyVoices[voice.route]?.config.role == .chords
            let commonHold = chordRole && harmonyVoices[voice.route]?.config.holdCommon == true
            let sustaining = !voice.muted && decision.action == .sustain && held[voice.route]?.isEmpty == false
            if !sustaining, let notes = held[voice.route], (voice.muted || (!commonHold && now >= voice.releaseAt) || (!chordRole && now >= voice.next)) {
                for note in notes.sorted() { guard release(voice.route, note: note) else { return false } }
            }
            if now >= voice.next {
                let gridStep: Int
                if voice.ensembleMask != nil {
                    let position=musicalClock.beats/voice.ensembleBeat
                    let base=Int(floor(position+0.000001))
                    let latest=base%2 == 1 && position+0.000001 < Double(base)+voice.swing ? base-1 : base
                    gridStep=max(voice.ensembleIndex ?? 0,latest)
                    voice.step += max(0,gridStep-(voice.ensembleIndex ?? gridStep))
                    voice.ensembleIndex=gridStep+1
                    let nextBeat=(Double(gridStep+1)+((gridStep+1)%2 == 1 ? voice.swing : 0))*voice.ensembleBeat
                    voice.next=now+(nextBeat-musicalClock.beats)*60/musicalClock.bpm
                } else {
                    let skipped=Int((now-voice.next)/voice.interval)
                    voice.next += Double(skipped+1)*voice.interval
                    voice.step += skipped
                    gridStep=voice.step
                }
                let hit = voice.ensembleMask.map { !$0.isEmpty && $0[gridStep % $0.count] } ?? (voice.ring?.contains(voice.step) ?? true)
                voice.step += 1
                let randomHit = Double.random(in: 0..<1, using: &voice.random)
                let amount = voice.noise.map { $0.frozen ? 0 : $0.rhythm * voice.chaos } ?? 1
                let orderedHit = Double(((voice.step - 1) * 7) % 16) / 16
                let threshold = orderedHit * (1 - amount) + randomHit * amount
                var availableNotes = voice.notes
                if availableNotes.isEmpty, let harmony, let data = harmonyVoices[voice.route], data.config.role != .independent {
                    availableNotes = data.tones[harmony.index(musicalClock)]
                }
                if !voice.muted && hit && !availableNotes.isEmpty && decision.action != .rest && decision.action != .sustain && threshold < voice.density {
                    var note: Int
                    var velocity = 88
                    if let settings = voice.noise {
                        let chaos = settings.frozen ? 0 : voice.chaos
                        let motifIndex = settings.motif[(voice.step - 1) % settings.motif.count] % availableNotes.count
                        let vary = Double.random(in: 0..<1, using: &voice.pitchRandom) < chaos * settings.pitch
                        let choice = vary ? voice.chance.pick(count: availableNotes.count, settings: settings,
                                                             random: &voice.pitchRandom) : motifIndex
                        let index = voice.pitchPosition.map { min(availableNotes.count - 1, Int(($0 * Double(availableNotes.count - 1)).rounded())) } ?? choice
                        note = availableNotes[index]
                        if voice.profile != .phase8 && Double.random(in: 0..<1, using: &voice.pitchRandom) < chaos * settings.outside {
                            note = Int.random(in: availableNotes.first!...availableNotes.last!, using: &voice.pitchRandom)
                        }
                        velocity += Int(Double.random(in: -38...38, using: &voice.random) * chaos * settings.velocity)
                    } else {
                        let nearby = availableNotes.filter { abs($0 - (voice.previous ?? $0)) <= 5 }
                        note = nearby.randomElement(using: &voice.pitchRandom) ?? availableNotes.randomElement(using: &voice.pitchRandom)!
                    }
                    if let position = voice.velocityPosition { velocity = 1 + Int(position * 126) }
                    velocity = max(1,Int(Double(velocity)*voice.velocityScale))
                    var sounding = [note]
                    if let harmony, let data = harmonyVoices[voice.route], data.config.role != .independent {
                        let chordIndex = harmony.index(musicalClock)
                        switch data.config.role {
                        case .roots:
                            sounding = data.roots[chordIndex].first.map { [$0] } ?? []
                        case .tones:
                            if Double.random(in: 0..<1, using: &voice.pitchRandom) < (voice.harmonicBias ?? data.config.bias) {
                                let tones=data.tones[chordIndex]
                                if voice.ensembleMask != nil {
                                    let previous=voice.previous ?? note
                                    sounding=tones.min { abs($0-note)*3+abs($0-previous) < abs($1-note)*3+abs($1-previous) }.map { [$0] } ?? []
                                } else { sounding = tones.randomElement(using: &voice.pitchRandom).map { [$0] } ?? [] }
                            }
                        case .arpeggio:
                            let tones = data.tones[chordIndex]
                            sounding = tones.isEmpty ? [] : [tones[(voice.step - 1) % tones.count]]
                        case .chords: sounding = data.voicings[chordIndex]
                        case .independent: break
                        }
                    }
                    if sounding.count == 1 {
                        let old = voice.previous ?? note
                        let nearest = availableNotes.indices.min { abs(availableNotes[$0] - old) < abs(availableNotes[$1] - old) } ?? 0
                        switch decision.action {
                        case .repeatNote: sounding = [old]
                        case .up: sounding = [availableNotes[min(availableNotes.count - 1, nearest + 1)]]
                        case .down: sounding = [availableNotes[max(0, nearest - 1)]]
                        case .octave: sounding = [availableNotes.min { abs($0 - old - 12) < abs($1 - old - 12) }!]
                        case .degree: sounding = [availableNotes[min(availableNotes.count - 1,max(0,decision.degree))]]
                        case .walk:
                            sounding = [availableNotes[min(availableNotes.count - 1,max(0,nearest + Int.random(in: -1...1,using:&voice.decisionRandom)))]]
                        case .wheel:
                            let weights = voice.noise?.weights ?? Array(repeating:1,count:8)
                            let mapped = availableNotes.indices.map { weights[$0 % 8] }
                            sounding = [availableNotes[ChanceState.weighted(mapped,random:&voice.decisionRandom)]]
                        case .chordTone:
                            if let harmony, let data=harmonyVoices[voice.route] {
                                sounding = data.tones[harmony.index(musicalClock)].randomElement(using:&voice.decisionRandom).map { [$0] } ?? sounding
                            }
                        default: break
                        }
                    }
                    if commonHold, let old = held[voice.route], !old.isEmpty {
                        let target = Set(sounding)
                        let shared = old.intersection(target)
                        let limit = Int.random(in: 1...max(1, min(3, harmonyVoices[voice.route]?.config.newNotes ?? 3)), using: &voice.random)
                        let additions = target.subtracting(old).sorted { a,b in
                            old.map { abs($0-a) }.min()! < old.map { abs($0-b) }.min()!
                        }
                        // Keep shared notes and enough old voices to replace at most the selected count.
                        let retained = shared.union(old.subtracting(shared).sorted().prefix(max(0, old.count-shared.count-limit)))
                        sounding = Array(retained.union(additions.prefix(min(limit,4-retained.count)))) .sorted()
                    }
                    let shared = commonHold ? (held[voice.route] ?? []).intersection(sounding) : Set<Int>()
                    if let oldNotes = held[voice.route] {
                        for old in oldNotes.subtracting(shared).sorted() { guard release(voice.route, note: old) else { return false } }
                    }
                    // Retain each note before sending, including a partially delivered chord.
                    for pitch in sounding where !shared.contains(pitch) {
                        held[voice.route, default: []].insert(pitch)
                        guard send(voice.route, [0x90 | voice.route.channel, UInt8(pitch), UInt8(max(1, min(127, velocity)))]) else { return false }
                    }
                    if let first = sounding.first {
                        note = first
                        hits.append(voice.route)
                        if pendingHits.count < 512 { pendingHits.append(voice.route) }
                        voice.previous = note
                        var distance = 1
                        if chordRole, let ring = voice.ring {
                            distance = (1...ring.steps).first { ring.contains(voice.step - 1 + $0) } ?? 1
                        }
                        voice.releaseAt = now + voice.interval * Double(distance) * voice.gate
                    }
                }
                if chanceActive {
                    voice.queuedDecision = noteChance.decide(random: &voice.decisionRandom)
                    if voice.queuedDecision?.action == .sustain {
                        voice.releaseAt = voice.next + voice.interval
                    } else if sustaining {
                        var distance = 1
                        if chordRole, let ring = voice.ring {
                            distance = (1...ring.steps).first { ring.contains(voice.step - 1 + $0) } ?? 1
                        }
                        voice.releaseAt = now + voice.interval * Double(distance) * voice.gate
                    }
                } else { voice.queuedDecision = nil }
            }
            storedVoices[index] = voice
        }
        return true
    }

    func stop(panic: Bool = false) -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        clock?.cancel(); clock = nil
        pendingHits = []
        storedVoices.removeAll()
        var success = true
        for (route, notes) in Array(held) {
            for note in notes.sorted() { if !release(route, note: note) { success = false } }
        }
        for route in Array(bent) { if !centerBend(route) { success = false } }
        danceStates.removeAll()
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
        stateLock.lock(); defer { stateLock.unlock() }
        storedVoices.removeAll()
        held.removeAll()
        used.removeAll()
        bent.removeAll(); danceStates.removeAll()
    }
}

extension Engine {
    private func tickDance(_ voice: inout Voice, requested: DanceSettings, now: Double) -> Bool {
        let route = voice.route
        let beat = musicalClock.beats
        var state = danceStates[route] ?? DanceRuntime(settings: requested, root: danceRoot,
            nextStep: voice.moduleNextBeat == 0 ? 0 : Int(ceil(beat * 4 - 0.000001)), random: voice.pitchRandom)
        func silence() -> Bool {
            for note in (held[route] ?? []).sorted() { if !release(route, note: note) { return false } }
            return centerBend(route)
        }
        if requested.family == .off {
            guard silence() else { return false }
            danceStates.removeValue(forKey: route)
            voice.essenceMask = nil
            voice.next = now + voice.interval; voice.releaseAt = now
            return true
        }
        if voice.muted { state.events.removeAll(); guard silence() else { return false } }
        // Latch musical edits on the next cycle; routing/mute/removal remain immediate.
        let cycle = state.settings.family.rhythm(state.settings.style).count
        let current = Int(floor(beat * 4 + 0.000001))
        if current >= state.nextStep {
            // Skip missed steps after sleep instead of bursting stale notes.
            if current > state.nextStep + 1 { state.events.removeAll(); guard silence() else { return false }; state.nextStep = current }
            let step = state.nextStep
            if step % cycle == 0 { state.settings = requested; state.root = danceRoot }
            let c = state.settings
            let rhythm = c.family.rhythm(c.style)
            let length = rhythm.count
            let position = step % length
            let phraseCycle = (step / length) % max(1,c.phrase)
            let answering = phraseCycle >= max(1,c.phrase / 2)
            let responseActive = Double((step / (length * max(1,c.phrase))) % 10) / 10 < c.response
            let space = responseActive && ((c.part == .lead && answering) || (c.part == .response && !answering))
            let weight = rhythm[position]
            var moduleRandom = PhraseRandom(state: (voice.moduleProgram?.seed ?? 0) &+ UInt64(step))
            let draw = voice.moduleProgram == nil ? Double.random(in: 0..<1, using: &state.random)
                : Double.random(in: 0..<1, using: &moduleRandom)
            let slow = [.aquatic,.lullaby,.modalDrone].contains(c.family)
            let active = weight >= 2 || (weight == 1 && draw < 0.25 + c.complexity * 0.75) || (!slow && weight == 0 && draw < c.complexity * c.intensity * 0.25)
            let start = Double(step) / 4
            if !voice.muted && !space && active && (c.part != .drone || (position == 0 && c.drone > 0)) {
                let mode = c.family.modal ? c.mode.semitones : (c.collection ?? c.family.defaultScale).degrees
                let motif = c.family.motif(c.style)
                // Sparse families advance the melody per sounded cell, not per silent step.
                let cell = slow ? position / (c.family == .lullaby ? 4 : 8) + (step / length) * 4 : position
                var degree = motif[cell % motif.count]
                if draw < c.variation {
                    degree += voice.moduleProgram == nil ? Int.random(in: -1...2, using: &state.random)
                        : Int.random(in: -1...2, using: &moduleRandom)
                }
                if c.part == .heterophony { degree += position % 3 == 0 ? 1 : 0 }
                if c.part == .response { degree = max(0,4-degree) }
                if c.part == .drone { degree = 0 }
                if c.part == .ostinato { degree = motif[cell % motif.count] == 0 ? 0 : min(4,mode.count-1) }
                degree = (degree % mode.count + mode.count) % mode.count
                let rootBase = voice.notes.min() ?? voice.profile.range.lowerBound
                let tonic = rootBase + pitchClass(state.root-rootBase)
                let candidates = voice.notes.isEmpty ? [tonic] : voice.notes
                let low = candidates.min()!, high = candidates.max()!
                var note = tonic + (c.part == .drone && c.fifth == true ? 7 : mode[degree]) + ((c.intensity > 0.7 && phraseCycle == c.phrase-1) || (c.family == .whimsy && answering) ? 12 : 0)
                while note > high && note-12 >= low { note -= 12 }
                note = max(low,min(high,note))
                // Phase8 receives slot triggers only, never inferred tuning or pitch bend.
                if voice.profile == .phase8 { note = candidates[position % candidates.count] }
                let bendOK = c.bendReady && route.endpoint != UInt32.max && voice.profile != .phase8
                let tuning = bendOK && c.family.modal && c.microtonal ? c.mode.cents(degree)/100 : 0
                let velocity = c.family == .acid ? Int(70 + (weight == 3 ? 55*c.accent : 0)) : 65 + Int(c.intensity*35) + (weight == 3 ? 20 : 0)
                let duration = c.part == .drone ? Double(length)/4*c.drone : c.family == .aquatic ? 1.6 : c.family == .lullaby ? 0.65 : c.family == .modalDrone ? 1.8 : 0.2
                let ornament = ![.acid,.aquatic,.modalDrone,.lullaby].contains(c.family) && [.lead,.response,.heterophony].contains(c.part) && voice.profile != .phase8 && draw < c.ornament
                if ornament {
                    let neighbor = max(low,min(high,note + (position % 2 == 0 ? 1 : -1)))
                    // Alternating grace, trill, repeated articulation and short scale run.
                    let pitches = position % 4 == 0 ? [neighbor,note,neighbor,note] : position % 4 == 1 ? [note,note] : position % 4 == 2 ? [max(low,note-2),max(low,note-1),note] : [neighbor,note]
                    for (i,pitch) in pitches.enumerated() {
                        state.events.append(DanceEvent(beat:start+Double(i)*0.035,note:pitch,velocity:velocity,bend:i == pitches.count-1 ? tuning : 0))
                    }
                } else {
                    state.events.append(DanceEvent(beat:start,note:note,velocity:velocity,bend:tuning))
                }
                if bendOK && draw < (c.family == .acid ? c.slide : c.bend) {
                    // One held voice, channel-wide bend; never bend a chord or a second voice.
                    for i in 1...4 {
                        let offset = min(Double(c.bendRange), c.bend * 2) * Double(i)/4
                        state.events.append(DanceEvent(beat:start+0.10+Double(i)*0.015,bend:tuning+offset))
                    }
                }
                state.events.append(DanceEvent(beat:start+duration,release:true))
            }
            state.nextStep = current + 1
        }
        voice.step = current + 1
        voice.essenceMask = state.settings.family.rhythm(state.settings.style).map { $0 > 0 }
        state.events.sort { $0.beat < $1.beat }
        while let event = state.events.first, event.beat <= beat + 0.000001 {
            state.events.removeFirst()
            if event.release { guard silence() else { return false }; continue }
            if let note = event.note {
                guard silence() else { return false }
                if state.settings.bendReady && route.endpoint != UInt32.max && voice.profile != .phase8 {
                    guard sendBend(route, semitones:event.bend, range:state.settings.bendRange) else { return false }
                }
                held[route,default:[]].insert(note)
                guard send(route,[0x90 | route.channel,UInt8(note),UInt8(max(1,min(127,event.velocity)))]) else { return false }
                voice.previous = note
                hits.append(route); if pendingHits.count < 512 { pendingHits.append(route) }
            } else if held[route]?.isEmpty == false {
                guard sendBend(route,semitones:event.bend,range:state.settings.bendRange) else { return false }
            }
        }
        danceStates[route] = state
        return true
    }
    private func sendBend(_ route: Route, semitones: Double, range: Int) -> Bool {
        let value = max(0,min(16383,8192 + Int(semitones / Double(max(1,range)) * 8192)))
        bent.insert(route) // retain on failure so panic retries the reset
        return send(route,[0xE0 | route.channel,UInt8(value & 127),UInt8(value >> 7)])
    }
}
