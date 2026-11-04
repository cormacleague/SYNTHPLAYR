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
    var ensembleMask: [Bool]? = nil
    var ensembleBeat = 0.25
    var ensembleIndex: Int? = nil
    var swing = 0.0
    var velocityScale = 1.0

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
            harmonyVoices.removeValue(forKey: route)
        }
        let survivors = Set(storedVoices.map(\.route))
        for voice in requested where !survivors.contains(voice.route) {
            used[voice.route] = voice.profile
            storedVoices.append(voice)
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
        if (storedVoices[i].ensembleMask == nil) != (mask == nil) || storedVoices[i].ensembleBeat != max(0.25,beats) { storedVoices[i].ensembleIndex=nil }
        storedVoices[i].ensembleMask=mask;storedVoices[i].ensembleBeat=max(0.25,beats)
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
        case .vibe, .tone, .attack, .decay, .release, .level, .noise, .duty: break
        }
    }

    func tick(_ now: Double) -> Bool {
        stateLock.lock(); defer { stateLock.unlock() }
        musicalClock.advance(now)
        hits = []
        for index in storedVoices.indices {
            var voice = storedVoices[index]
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
            let sustaining = !voice.muted && decision.action == .sustain && held[voice.route]?.isEmpty == false
            if !sustaining, let notes = held[voice.route], (voice.muted || now >= voice.releaseAt || (!chordRole && now >= voice.next)) {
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
                    if let oldNotes = held[voice.route] {
                        for old in oldNotes.sorted() { guard release(voice.route, note: old) else { return false } }
                    }
                    // Retain each note before sending, including a partially delivered chord.
                    for pitch in sounding {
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
    }
}
