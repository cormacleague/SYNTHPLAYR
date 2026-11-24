import AppKit
import SwiftUI
private typealias AppState<Value> = SwiftUI.State<Value>

struct Track: Identifiable, Codable {
    var id = UUID()
    var enabled = false
    var profile: Profile
    var destination: UInt32 = 0
    var channel = 1
    var low: Int
    var high: Int
    var transpose = false
    var density: Double
    var gate = 0.65
    var division: Int
    var ring = Ring()
    var euclidean = true
    var locked = false
    var pitchSeed = UInt64.random(in: UInt64.min...UInt64.max)
    let previewChannel: UInt8
    var vibeValues: [UInt8: Int] = [:]
    var vibeGroup = ""
    var noise = NoiseSettings()
    var internalSettings = InternalSettings()
    var harmonyRole = HarmonyRole.independent
    var chordBias = 0.8
    var holdCommon: Bool? = nil
    var newNotes: Int? = nil
    var dance: DanceSettings? = nil
    var useChance = false
    var mixer: TrackMix? = nil
    var muted = false

    init(_ profile: Profile, density: Double, division: Int, previewChannel: UInt8) {
        self.previewChannel = previewChannel
        self.profile = profile
        low = profile.range.lowerBound
        high = profile.range.upperBound
        self.density = density
        self.division = division
    }

    var displayName: String {
        guard usesPreview else { return profile == .software ? "Generic MIDI" : profile.rawValue }
        guard internalSettings.sound == .profile else { return internalSettings.sound.rawValue }
        return displayNameForProfile
    }

    var displayNameForProfile: String {
        switch profile {
        case .matriarch, .software: return "Saw lead"
        case .sirin: return "Square bass"
        case .phase8: return "Resonator bells"
        }
    }

    mutating func selectSoftware(_ software: Bool) {
        guard software != usesPreview else { return }
        destination = software ? PreviewSynth.endpoint : 0
        vibeValues = [:]
    }

    var usesPreview: Bool { destination == PreviewSynth.endpoint }

    /// Preview tracks ignore the channel stepper and always get their own synth voice.
    var route: Route {
        Route(endpoint: destination, channel: usesPreview ? previewChannel : UInt8(channel - 1))
    }

    /// The notes this track can actually play, which for Phase8 depends on the transpose setting.
    var noteRange: ClosedRange<Int> {
        if profile == .phase8 { return transpose ? 60...67 : 36...43 }
        return low...max(low, high)
    }
}

final class PlaybackDisplay: ObservableObject {
    @Published var positions: [Route: Int] = [:]
    @Published var pendingModules: Set<Route> = []
    @Published var essenceMasks: [Route: [Bool]] = [:]
    @Published var waveValues: [UUID: Double] = [:]
    var seconds = 0.0
    @Published var turns = 0
    @Published var chordIndex = 0
    @Published var ensembleResult = "Ready"
    var ensembleWeather = Weather()
    var ensembleScene = "Home"
    var ensembleSeconds = 0.0
}

final class Session: ObservableObject {
    let display = PlaybackDisplay()
    @Published var modules: [InstrumentModule] = []
    @Published var moduleIssues: [UUID: String] = [:]
    var moduleScores: [UUID: (key: ModuleScoreKey, notes: [[Int]])] = [:]
    var modulePatches: [UInt8: InternalSound] = [:]
    var moduleRoutes: [UUID: Route] = [:]
    @Published var algorhythm = AlgorhythmSettings()
    var ensemble = AlgorhythmRuntime()
    @Published var harmony = HarmonySettings()
    @Published var decision = ChanceConfig()
    @Published var harmonyError = ""
    private var liveOwners: [Route: UUID] = [:]
    private var lastHarmonySettings: HarmonySettings?
    private var lastHarmonyRoot = -1
    private var lastHarmonyScale = Scale.minor
    private var lastHarmonyConfigs: [Route: HarmonyVoiceConfig] = [:]
    @Published var tracks = [
        Track(.matriarch, density: 0.75, division: 2, previewChannel: 0)
    ]
    @Published var masterTrack: UUID? = nil
    @Published var turnEvents: [TurnEvent] = []
    @Published var turnMessage = "events run at completed master-ring turns"
    private var handledTurn = 0
    private var turnRandom = PhraseRandom()
    @Published var chaos = 0.5
    @Published var motions: [MotionWave] = []
    var motionValues: [UUID: Double] = [:]
    var elapsed = 0.0
    @Published var diceSides = 6
    @Published var rollScope = "Pitch"
    @Published var visualDieSides = 6
    @Published var visualDieFace: Int? = nil
    @Published var visualRollSerial = 0
    @Published var rollResult = "Roll dice or spin the weighted wheel."
    @Published var wheelResult = 0
    @Published var wheelTurns = 0.0
    @Published var rollSource: UUID? = nil
    @Published var rollOnHit = false
    var chanceRandom = PhraseRandom(state: 1)
    var motionRuntime: [UUID: MotionRuntime] = [:]
    private var transportStart = 0.0
    private var nextMotion = 0.0
    private var controlCursor = 0
    private var lastAutoRoll = -Double.infinity
    private var lastRollSeed: Int? = nil
    @Published var outputs: [Destination] = []
    @Published var bpm = 108.0
    @Published var root = 0
    @Published var scale = Scale.minor
    var playheads: [Route: Int] = [:]
    @Published var seed = Int.random(in: 1...999999)
    @Published var capture: Snapshot?
    struct Snapshot: Codable {
        let tracks: [Track]
        let bpm: Double
        let root: Int
        let scale: Scale
        let seed: Int
        let chaos: Double
        let motions: [MotionWave]
        let diceSides: Int
        let rollScope: String
        let rollSource: UUID?
        let rollOnHit: Bool
        let masterTrack: UUID?
        let turnEvents: [TurnEvent]
        let harmony: HarmonySettings
        let decision: ChanceConfig
        var algorhythm: AlgorhythmSettings? = nil
        var modules: [InstrumentModule]? = nil
    }
    @Published var confirmReset = false
    let midi = MIDI()
    lazy var sendControl: Engine.Send = { [midi, trace] route, bytes in
        let result = midi.send(route, bytes); trace.record(route, bytes, success: result); return result
    }
    let preview: PreviewSynth

    init(preview: PreviewSynth = PreviewSynth()) {
        self.preview = preview
    }
    let activity = NoteActivity()
    let trace = MIDITrace()
    lazy var engine = Engine { [midi, preview, activity, trace] route, bytes in
        let sent = route.endpoint == PreviewSynth.endpoint
            ? preview.send(bytes) : midi.send(route, bytes)
        trace.record(route, bytes, success: sent)
        if sent { activity.observe(route, bytes, at: ProcessInfo.processInfo.systemUptime) }
        return sent
    }
    private(set) var playbackID = UUID()
    @Published var running = false
    @Published var fault = false
    @Published var message = "Enable a track and choose its output."
    private var timer: Timer?
    private var nextConnectionCheck = 0.0
    private var playingModules = true
    private var moduleSoloActive = false

    static let maximumTracks = 16

    func addTrack() {
        guard !fault, tracks.count < Self.maximumTracks,
              let slot = (UInt8(0)..<16).first(where: { candidate in
                  !tracks.contains(where: { $0.previewChannel == candidate })
              }) else { return }
        tracks.append(Track(.matriarch, density: 0.75, division: 2, previewChannel: slot))
        message = "Choose the new synth and its output."
    }

    func addInternal(_ sound: InternalSound) {
        let count = tracks.count
        addTrack()
        guard tracks.count > count else { return }
        let index = tracks.count - 1
        tracks[index].enabled = true
        tracks[index].destination = PreviewSynth.endpoint
        tracks[index].internalSettings.sound = sound
        tracks[index].profile = .software
        tracks[index].density = 1
        tracks[index].division = 4
        tracks[index].ring = Ring(steps: 16, hits: sound == .kick ? 4 : sound == .snare ? 2 : 8,
                                  rotation: sound == .snare ? 4 : 0)
        tracks[index].noise.pitch = sound.percussion ? 0 : 0.5
        if sound == .hat || sound == .shaker { tracks[index].internalSettings.tone = 0.95 }
        if sound == .snare { tracks[index].internalSettings.tone = 0.8 }
        message = "Added \(sound.rawValue). \(running ? "Joining playback." : "Press Play to hear it.")"
    }

    func addHarmonyDemo() {
        guard !running, !fault, tracks.count <= Self.maximumTracks - 3 else { return }
        algorhythm.enabled = false
        root = 4; scale = .minor; harmony = HarmonySettings(); harmony.enabled = true
        addInternal(.pad)
        let pad = tracks.count - 1
        tracks[pad].harmonyRole = .chords; tracks[pad].ring.hits = 1; tracks[pad].gate = 0.95
        tracks[pad].high = 76; tracks[pad].internalSettings.level = 0.35
        masterTrack = tracks[pad].id
        addInternal(.bass)
        let bass = tracks.count - 1
        tracks[bass].harmonyRole = .roots; tracks[bass].low = 36; tracks[bass].high = 55
        tracks[bass].ring.hits = 4
        addInternal(.chipLead)
        let arp = tracks.count - 1
        tracks[arp].harmonyRole = .arpeggio; tracks[arp].low = 60; tracks[arp].high = 84
        tracks[arp].internalSettings.level = 0.2
        message = "Added chord pad, root bass and chip arpeggio. Press Play."
    }

    var drumKitSounds: [InternalSound] {
        let kit: [InternalSound] = [.kick, .snare, .hat]
        let missing = kit.filter { sound in !tracks.contains { $0.usesPreview && $0.internalSettings.sound == sound } }
        return missing.isEmpty ? kit : missing
    }
    var availableTrackSlots: Int { Self.maximumTracks - tracks.count }
    var canAddDrumKit: Bool { !fault && availableTrackSlots >= drumKitSounds.count }
    var drumKitHelp: String { "Adds \(drumKitSounds.count) missing/new drum voices · \(availableTrackSlots) of 16 slots free" }
    func addDrumKit() {
        guard canAddDrumKit else { message = drumKitHelp; return }
        let sounds = drumKitSounds
        for sound in sounds { addInternal(sound) }
    }

    func removeTrack(_ id: UUID) {
        guard !fault, tracks.contains(where: { $0.id == id }) else { return }
        if running {
            let owned = liveOwners.first(where: { $0.value == id })?.key
                ?? (liveOwners.isEmpty ? tracks.first(where: { $0.id == id })?.route : nil)
            let remaining = engine.voices.filter { $0.route != owned }
            guard engine.reconcile(remaining) else { stop(panic: true); return }
        }
        guard !fault else { return }
        if let track=tracks.first(where: {$0.id==id}) {preview.resetMix(channel:track.previewChannel)}
        tracks.removeAll { $0.id == id }
        liveOwners = liveOwners.filter { $0.value != id }
        algorhythm.roles.removeValue(forKey:id)
        algorhythm.beatSettings.roles.removeValue(forKey:id)
        ensemble.parts.removeValue(forKey:id)
        for index in motions.indices {
            motions[index].targets.removeAll { $0.trackID == id }
            if motions[index].trigger == id { motions[index].trigger = nil }
        }
        if rollSource == id { rollSource = nil }
        if masterTrack == id { masterTrack = nil }
        turnEvents.removeAll { $0.target == id }
        message = tracks.isEmpty ? "Add a synth to start a new setup." : "Synth removed."
    }

    func changeVibe(_ id: UUID, cc: UInt8, value: Int, fromAutomation: Bool = false) {
        guard !fault, let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        let track = tracks[index]
        guard !track.usesPreview, outputs.contains(where: { $0.id == track.destination }),
              let parameter = track.profile.vibeParameters.first(where: { $0.cc == cc }),
              let messages = parameter.messages(channel: track.route.channel, value: value) else { return }
        guard !tracks.contains(where: { $0.id != id && $0.route == track.route }) else {
            message = "Vibes needs a unique output/channel pair for this synth."
            return
        }
        if !fromAutomation {
            for wave in motions.indices {
                for target in motions[wave].targets.indices where motions[wave].targets[target].trackID == id
                    && motions[wave].targets[target].kind == .vibe && motions[wave].targets[target].cc == cc
                    && motions[wave].targets[target].enabled {
                    motions[wave].targets[target].enabled = false
                    message = "Manual override paused this Vibes destination; re-arm it in waves."
                }
            }
        }
        guard track.vibeValues[cc] != value else { return }
        for bytes in messages {
            guard sendControl(track.route, bytes) else {
                tracks[index].vibeValues.removeValue(forKey: cc)
                if running { stop(panic: true) }
                message = "Vibes send failed. Check the USB connection and refresh outputs."
                return
            }
        }
        tracks[index].vibeValues[cc] = value
    }

    func choose() {
        guard !running, !fault else { return }
        bpm = Double(Int.random(in: 76...128))
        root = Int.random(in: 0...11)
        scale = Scale.allCases.filter { $0 != .chromatic }.randomElement() ?? .minor
        for index in tracks.indices where !tracks[index].locked {
            let profile = tracks[index].profile
            let hits = profile == .sirin ? 4 : profile == .phase8 ? 7 : 5
            tracks[index].ring = Ring(steps: 16, hits: hits, rotation: Int.random(in: 0..<16))
            tracks[index].euclidean = true
            tracks[index].division = 4
            tracks[index].density = 0.9
            rerollPitch(index)
        }
        message = "You Choose set \(Int(bpm)) BPM and \(scale.label)."
    }

    func rerollPitch(_ index: Int) {
        guard !running, !fault, !tracks[index].locked else { return }
        tracks[index].pitchSeed = UInt64.random(in: UInt64.min...UInt64.max)
    }

    func save() {
        capture = Snapshot(tracks: tracks, bpm: bpm, root: root, scale: scale, seed: seed,
                           chaos: chaos, motions: motions, diceSides: diceSides, rollScope: rollScope,
                           rollSource: rollSource, rollOnHit: rollOnHit, masterTrack: masterTrack, turnEvents: turnEvents, harmony: harmony, decision: decision, algorhythm: algorhythm, modules: modules)
        message = "Captured settings and random seeds."
    }

    func restore() {
        guard let capture, !fault else { return }
        let wasRunning = running
        if wasRunning { stop() }
        guard !fault else { return }
        tracks = capture.tracks
        modules = capture.modules ?? []
        moduleIssues = [:]
        moduleRoutes = [:]
        // Hardware can be edited outside the app. Restoring a composition sends no CCs.
        for index in tracks.indices { tracks[index].vibeValues = [:] }
        bpm = capture.bpm
        root = capture.root
        scale = capture.scale
        seed = capture.seed
        chaos = capture.chaos
        motions = capture.motions
        diceSides = capture.diceSides
        rollScope = capture.rollScope
        rollSource = capture.rollSource
        rollOnHit = capture.rollOnHit
        masterTrack = capture.masterTrack
        turnEvents = capture.turnEvents
        harmony = capture.harmony
        decision = capture.decision
        algorhythm = capture.algorhythm ?? AlgorhythmSettings()
        ensemble.reset(seed:seed,weather:algorhythm.weather)
        lastHarmonySettings = nil
        if wasRunning { play(tracks, bpm: bpm, root: root, scale: scale) }
        else { message = "Capture restored. Press Play to replay from the beginning." }
    }

    func rotate(_ index: Int, to value: Int) {
        tracks[index].ring.rotation = value
        if tracks[index].enabled { engine.rotate(tracks[index].route, to: value) }
    }

    func play(_ tracks: [Track], bpm: Double, root: Int, scale: Scale, includeModules: Bool = true) {
        guard !fault, !running else { return }
        harmony.anchor = 0
        ensemble.reset(seed:seed,weather:algorhythm.weather)
        if harmony.enabled && !algorhythm.enabled {
            do { _ = try harmony.plan(key: root, scale: scale) }
            catch { message = error.localizedDescription; return }
        }
        let available = midi.destinations()
        if includeModules { outputs = available }
        let endpoints = Set(available.map(\.id))
        let start = ProcessInfo.processInfo.systemUptime
        var voices: [Voice] = []
        for track in tracks where track.enabled {
            guard track.usesPreview || endpoints.contains(track.destination),
                  (1...16).contains(track.channel) else {
                message = "Choose an available output and channel 1–16 for each enabled track."
                return
            }
            let notes = Voice.pool(track.profile, transposed: track.transpose, low: track.low,
                                   high: track.high, root: root, scale: scale)
            guard !notes.isEmpty || (harmony.enabled && track.harmonyRole != .independent && track.profile != .phase8) else {
                message = "\(track.displayName) needs a valid range containing a scale note."
                return
            }
            if track.usesPreview {
                preview.configure(channel: track.route.channel, profile: track.profile,
                                  notes: notes, root: root, scale: scale)
                preview.setSound(channel: track.route.channel, settings: track.internalSettings, profile: track.profile)
            }
            voices.append(Voice(route: track.route, profile: track.profile, notes: notes,
                                density: track.density, gate: track.gate,
                                interval: 60 / bpm / Double(track.division), next: start,
                                ring: track.euclidean ? track.ring : nil,
                                random: PhraseRandom(state: UInt64(clamping: seed) &+ UInt64(track.previewChannel)),
                                pitchRandom: PhraseRandom(state: track.pitchSeed), noise: track.noise, chaos: chaos, decisionRandom: PhraseRandom(state: track.pitchSeed ^ 0x4348414E4345), muted: track.muted))
        }
        var owners: [Route: UUID] = [:]
        for track in tracks where track.enabled {
            guard owners.updateValue(track.id, forKey: track.route) == nil else {
                message = "Give each enabled track its own output and channel."
                return
            }
        }
        playingModules = includeModules
        moduleSoloActive = false
        if includeModules {
            let assigned = moduleVoices(reserving: voices, tracks: self.tracks, endpoints: available, at: start)
            voices += assigned.voices.map { assignedVoice in
                var voice = assignedVoice
                voice.moduleNextBeat = 0
                return voice
            }
            owners.merge(assigned.owners) { track, _ in track }
            moduleSoloActive = assigned.soloActive
            moduleRoutes = assigned.routes
            moduleIssues = assigned.issues
        }
        if voices.contains(where: { $0.route.endpoint == PreviewSynth.endpoint }), !preview.start() {
            message = "Preview audio could not start. Check the Mac's sound output."
            return
        }
        guard engine.start(voices) else {
            preview.sleepSoon()
            message = "Enable a track or connect an output for a module."
            return
        }
        lastHarmonySettings = nil
        engine.installChance(decision, routes: Set(self.tracks.filter(\.useChance).map(\.route)))
        engine.installDance(Dictionary(uniqueKeysWithValues: tracks.filter { $0.enabled }.map { ($0.route, $0.dance ?? DanceSettings()) }), root: root)
        applyHarmony()
        playbackID = UUID()
        transportStart = start
        nextMotion = start
        elapsed = 0
        motionRuntime = [:]
        motionValues = [:]
        lastAutoRoll = -.infinity
        chanceRandom = PhraseRandom(state: UInt64(clamping: seed))
        lastRollSeed = seed
        liveOwners = owners
        running = true
        message = modules.isEmpty || !includeModules ? "Playing \(voices.count) track(s)." : "Playing \(voices.count) output(s)."
        nextConnectionCheck = start
        handledTurn = 0
        display.turns = 0
        turnRandom = PhraseRandom(state: UInt64(clamping: seed) ^ 0x5455524E)
        engine.resetClock(bpm: bpm, turnLength: masterLength, at: start)
        updateMotion(at:0)
        guard running else { return }
        engine.startClock()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.tick()
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if now >= nextConnectionCheck {
            nextConnectionCheck = now + 0.25
            let endpoints = Set(midi.destinations().map(\.id))
            let previewing = engine.voices.contains { $0.route.endpoint == PreviewSynth.endpoint }
            if previewing && preview.failed {
                stop(panic: true)
                message = "Preview audio stopped. " + message
                return
            }
            if engine.voices.contains(where: {
                $0.route.endpoint != PreviewSynth.endpoint && !endpoints.contains($0.route.endpoint)
            }) {
                stop(panic: true)
                message = "A MIDI output disconnected. " + message
                return
            }
        }
        if now >= nextMotion {
            elapsed = now - transportStart
            nextMotion = now + 0.05
            updateMotion(at: elapsed)
            guard running else { return }
        }
        if engine.failed {
            stop(panic: true)
            message = "MIDI send failed. " + message
            return
        }
        processTurns()
        let time = engine.musicalTime
        let harmony = activeHarmony
        let chord = harmony.index(at: harmony.unit == .turns ? Double(time.turns) : time.beats)
        if display.chordIndex != chord { display.chordIndex = chord }
        handleHits(at: now)
        let voices = engine.voices
        let pending = Set(voices.filter { $0.pendingModuleProgram != nil }.map(\.route))
        if display.pendingModules != pending { display.pendingModules = pending }
        let masks = Dictionary(uniqueKeysWithValues: voices.compactMap { voice in voice.essenceMask.map { (voice.route,$0) } })
        if display.essenceMasks != masks { display.essenceMasks = masks }
        let positions = Dictionary(uniqueKeysWithValues: voices.compactMap { voice -> (Route, Int)? in
            if let position = voice.modulePosition { return (voice.route, position) }
            if let mask = voice.essenceMask, !mask.isEmpty { return (voice.route,max(0,voice.step-1) % mask.count) }
            if let mask = voice.ensembleMask, !mask.isEmpty, let next = voice.ensembleIndex, next > 0 {
                return (voice.route, (next - 1) % mask.count)
            }
            guard let ring = voice.ring, voice.step > 0 else { return nil }
            return (voice.route, (voice.step - 1) % ring.steps)
        })
        if positions != playheads { playheads = positions; display.positions = positions }
    }

    func handleHits(at now: Double) {
        for route in engine.takeHits() {
            guard let source = self.tracks.first(where: { $0.route == route }) else { continue }
            for wave in motions where wave.enabled && wave.trigger == source.id {
                motionRuntime[wave.id, default: MotionRuntime()].resetAt = now - transportStart
            }
            if rollOnHit, rollSource == source.id, now - lastAutoRoll >= 0.25 {
                lastAutoRoll = now
                roll(wheel: true)
            }
        }
    }

    func advanceHarmony() {
        if algorhythm.enabled {
            guard var h=ensemble.harmony, !h.steps.isEmpty else { return }
            h.cursor=(h.index(at:engine.musicalTime.beats)+1)%h.steps.count
            h.anchor=engine.musicalTime.beats;ensemble.harmony=h;applyHarmony();return
        }
        guard !harmony.steps.isEmpty else { return }
        let time = engine.musicalTime
        let units = harmony.unit == .turns ? Double(time.turns) : time.beats
        harmony.cursor = (harmony.index(at: units) + 1) % harmony.steps.count
        harmony.anchor = units
        display.chordIndex = harmony.cursor
        engine.installDance(Dictionary(uniqueKeysWithValues: tracks.filter { $0.enabled }.map { ($0.route, $0.dance ?? DanceSettings()) }), root: root)
        applyHarmony()
    }

    func applyHarmony() {
        let harmony = activeHarmony
        var configs: [Route: HarmonyVoiceConfig] = [:]
        for track in effectiveTracks where track.enabled {
            // Phase8 keeps physical slot assignments. Percussion remains non-harmonic.
            let role = track.profile == .phase8 || (track.usesPreview && track.internalSettings.sound.percussion)
                ? HarmonyRole.independent : track.harmonyRole
            configs[track.route] = HarmonyVoiceConfig(role: role, bias: algorhythm.enabled ? 0.8 : track.chordBias,
                low: track.low, high: max(track.low, track.high),
                maximumNotes: track.usesPreview || track.profile == .matriarch || track.profile == .software ? 4 : 1,
                holdCommon: track.profile == .matriarch && track.holdCommon == true, newNotes: track.newNotes ?? 3)
        }
        guard lastHarmonySettings != harmony || lastHarmonyRoot != root || lastHarmonyScale != scale || lastHarmonyConfigs != configs else { return }
        do {
            let plan = harmony.enabled ? try harmony.plan(key: root, scale: scale) : nil
            engine.installHarmony(plan, configs: configs)
            lastHarmonySettings = harmony; lastHarmonyRoot = root; lastHarmonyScale = scale; lastHarmonyConfigs = configs
            if !harmonyError.isEmpty { harmonyError = "" }
        } catch {
            let detail = error.localizedDescription + " Playback keeps the last valid progression."
            if harmonyError != detail { harmonyError = detail }
        }
    }

    var masterLength: Double {
        if algorhythm.enabled { return 4 }
        let track = tracks.first(where: { $0.id == masterTrack }) ?? tracks.first(where: { $0.enabled }) ?? tracks.first
        return track.map { Double($0.ring.steps) / Double($0.division) } ?? 4
    }

    func processTurns() {
        let completed = engine.musicalTime.turns
        guard completed > handledTurn else { return }
        // Bound catch-up after sleep; long-running active sessions process each turn normally.
        let first = max(handledTurn + 1, completed - 255)
        for turn in first...completed {
            for event in turnEvents where event.enabled && event.due(turn) {
                guard Double.random(in: 0..<1, using: &turnRandom) < event.probability else { continue }
                let indices = tracks.indices.filter { !tracks[$0].locked && (event.target == nil || tracks[$0].id == event.target) }
                switch event.action {
                case .rotate:
                    for index in indices { rotate(index, to: (tracks[index].ring.rotation + 1) % tracks[index].ring.steps) }
                case .motif:
                    for index in indices where !tracks[index].noise.frozen {
                        tracks[index].noise.motif = (0..<8).map { _ in Int.random(in: 0..<8, using: &turnRandom) }
                    }
                case .density:
                    for index in indices { tracks[index].density = event.amount }
                case .chaos: chaos = event.amount
                case .scale: scale = event.scale
                case .advanceChord: advanceHarmony()
                case .rollScale:
                    let face = Int.random(in: 0..<event.diceSides, using: &turnRandom)
                    recordVisualDie(sides: event.diceSides, face: face)
                    scale = event.dieScales[face]
                    rollResult = "turn \(turn): d\(event.diceSides) = \(face + 1) → \(scale.label)"
                case .musicalDice:
                    let face = Int.random(in: 0..<event.diceSides, using: &turnRandom)
                    applyMusicalDie(event, face: face)
                case .rollDice:
                    let face = Int.random(in: 0..<event.diceSides, using: &turnRandom)
                    roll(wheel: false, sides: event.diceSides, suppliedOutcome: face)
                case .mixLevel, .pan, .lowpass, .highpass, .drive, .reverb, .delay, .flange, .crush, .granular, .grainSize, .grainPitch, .grainPosition:
                    if let kind=event.action.mixTarget {
                        for index in indices where tracks[index].usesPreview { tracks[index].mix.modulate(kind,value:event.amount) }
                    }
                case .wavePhase:
                    for index in motions.indices { motions[index].phase = event.amount }
                }
                turnMessage = "turn \(turn): \(event.action.rawValue)"
            }
        }
        handledTurn = completed
        display.turns = completed
    }

    func addMotion() {
        guard !running, !fault, motions.count < 8 else { return }
        var wave = MotionWave()
        wave.seed = UInt64(clamping: seed) &+ UInt64(motions.count)
        if let track = tracks.first { wave.targets = [MotionTarget(trackID: track.id)] }
        motions.append(wave)
    }

    func roll(wheel: Bool, sides: Int? = nil, suppliedOutcome: Int? = nil) {
        let sides = sides ?? diceSides
        guard !fault else { return }
        if lastRollSeed != seed { chanceRandom = PhraseRandom(state: UInt64(clamping: seed)); lastRollSeed = seed }
        let wasRunning = running
        let eligible = tracks.indices.filter { !tracks[$0].locked && !tracks[$0].noise.frozen }
        guard let first = eligible.first else { rollResult = "Unlock or unfreeze a track first."; return }
        let result = suppliedOutcome ?? (wheel ? ChanceState.weighted(tracks[first].noise.weights, random: &chanceRandom)
            : Int.random(in: 0..<sides, using: &chanceRandom))
        if !wheel { recordVisualDie(sides: sides, face: result) }
        wheelResult = result % 8
        wheelTurns += 1080 + Double(result) * 45
        rollResult = wheel ? "Wheel: degree/slot \(result + 1)" : "d\(sides): \(result + 1)"
        for index in eligible {
            if rollScope == "Pitch" || rollScope == "All" {
                tracks[index].noise.motif = (0..<8).map { step in (result + step * Int.random(in: 0...3, using: &chanceRandom)) % 8 }
                tracks[index].noise.motif[0] = result % 8
                tracks[index].pitchSeed = chanceRandom.next()
            }
            if rollScope == "Rhythm" || rollScope == "All" {
                rotate(index, to: result % tracks[index].ring.steps)
            }
            if rollScope == "Vibes" || rollScope == "All" {
                let track = tracks[index]
                let known = track.profile.vibeParameters.filter { $0.choices.isEmpty && track.vibeValues[$0.cc] != nil }
                // One known control per synth per roll keeps multi-synth rolls bounded.
                for parameter in known.isEmpty ? [] : [known[result % known.count]] {
                    // Only nudge controls with known values; never invent the hardware's baseline.
                    guard let current = track.vibeValues[parameter.cc] else { continue }
                    let offset = Double.random(in: -1...1, using: &chanceRandom) * chaos * track.noise.vibes * 0.25
                    let value = Int((unit(Double(current) / Double(parameter.maximum) + offset) * Double(parameter.maximum)).rounded())
                    changeVibe(track.id, cc: parameter.cc, value: value)
                    if fault || (wasRunning && !running) { return }
                }
            }
        }
    }

    /// Called on the main/control thread; admission cannot interrupt other tracks.
    func reconcileTracks(at now: Double) {
        guard running, !fault else { return }
        let endpoints = Set(outputs.map(\.id))
        var routes: Set<Route> = []
        var requested: [Voice] = []
        var owners: [Route: UUID] = [:]
        let current = Dictionary(uniqueKeysWithValues: engine.voices.map { ($0.route, $0) })
        // Existing owners win collisions regardless of where new tracks sit in the list.
        let ordered = tracks.indices.sorted {
            let a = (1...16).contains(tracks[$0].channel) && liveOwners[tracks[$0].route] == tracks[$0].id
            let b = (1...16).contains(tracks[$1].channel) && liveOwners[tracks[$1].route] == tracks[$1].id
            return a && !b
        }
        for index in ordered where tracks[index].enabled {
            let track = tracks[index]
            guard (1...16).contains(track.channel), track.usesPreview || endpoints.contains(track.destination) else {
                tracks[index].enabled = false
                message = "Track left off: select an available output and channel."
                continue
            }
            guard routes.insert(track.route).inserted else {
                tracks[index].enabled = false
                message = "Track left off: that output/channel is already playing."
                continue
            }
            if let voice = current[track.route], liveOwners[track.route] == track.id, voice.profile == track.profile {
                requested.append(voice); owners[track.route] = track.id; continue
            }
            let notes = Voice.pool(track.profile, transposed: track.transpose, low: track.low,
                                   high: track.high, root: root, scale: scale)
            guard !notes.isEmpty || (harmony.enabled && track.harmonyRole != .independent && track.profile != .phase8) else {
                tracks[index].enabled = false; message = "Track left off: choose a playable pitch range."; continue
            }
            if track.usesPreview {
                preview.configure(channel: track.route.channel, profile: track.profile, notes: notes, root: root, scale: scale)
                preview.setSound(channel: track.route.channel, settings: track.internalSettings, profile: track.profile)
                guard preview.start() else {
                    tracks[index].enabled = false; message = "Internal audio could not start; other tracks continue."; continue
                }
            }
            let interval = 60 / bpm / Double(track.division)
            let steps = floor(engine.musicalTime.beats * Double(track.division)) + 1
            let next = now + max(0, steps / Double(track.division) - engine.musicalTime.beats) * 60 / bpm
            requested.append(Voice(route: track.route, profile: track.profile, notes: notes,
                density: track.density, gate: track.gate, interval: interval, next: next,
                ring: track.euclidean ? track.ring : nil,
                random: PhraseRandom(state: UInt64(clamping: seed) &+ UInt64(track.previewChannel)),
                pitchRandom: PhraseRandom(state: track.pitchSeed), noise: track.noise, chaos: chaos,
                decisionRandom: PhraseRandom(state: track.pitchSeed ^ 0x4348414E4345), muted: track.muted))
            owners[track.route] = track.id
        }
        if playingModules {
            let assigned = moduleVoices(reserving: requested, tracks: tracks, endpoints: outputs, at: now)
            requested += assigned.voices
            owners.merge(assigned.owners) { track, _ in track }
            moduleSoloActive = assigned.soloActive
            moduleRoutes = assigned.routes
            if moduleIssues != assigned.issues { moduleIssues = assigned.issues }
        }
        let replacing = Set(owners.keys.filter { liveOwners[$0] != nil && liveOwners[$0] != owners[$0] })
        guard engine.reconcile(requested, replacing: replacing) else {
            stop(panic: true); message = "Track cleanup failed. " + message; return
        }
        if owners != liveOwners || requested.contains(where: { current[$0.route]?.profile != $0.profile }) { lastHarmonySettings = nil }
        liveOwners = owners
    }

    func updateMotion(at seconds: Double) {
        guard running, !fault else { return }
        updateComposition(at: ProcessInfo.processInfo.systemUptime)
        guard running else { return }
        reconcileTracks(at: ProcessInfo.processInfo.systemUptime)
        guard running else { return }
        engine.installDance(Dictionary(uniqueKeysWithValues: tracks.filter { $0.enabled }.map { ($0.route, $0.dance ?? DanceSettings()) }), root: root)
        applyHarmony()
        engine.installChance(decision, routes: Set(tracks.filter(\.useChance).map(\.route)))
        engine.setClock(bpm: bpm, turnLength: masterLength, at: ProcessInfo.processInfo.systemUptime)
        for track in effectiveTracks where track.enabled {
            let pool = Voice.pool(track.profile, transposed: track.transpose, low: track.low,
                                  high: track.high, root: root, scale: scale)
            do {
                engine.updateMusical(track.route, notes: pool, interval: 60 / bpm * (rhythmPart(track)?.intervalBeats ?? (1 / Double(track.division))),
                                     ring: track.euclidean ? track.ring : nil,
                                     now: ProcessInfo.processInfo.systemUptime)
            }
            let part = rhythmPart(track)
            let beat = algorhythm.beatSettings.part(track) != nil
            engine.expression(track.route,mask:part?.mask,beats:part?.intervalBeats ?? 0.25,
                swing:beat ? (algorhythm.beatSettings.preset == .trap ? 0 : algorhythm.beatSettings.swing) : part == nil ? 0 : algorhythm.swing,velocity:beat || part == nil ? 1 : 0.5+ensemble.currentWeather.density*0.4)
            engine.configure(track.route, density: track.density, gate: track.gate, noise: track.noise, chaos: chaos, muted: track.muted || moduleSoloActive)
            if part != nil { engine.modulate(track.route,kind:.chordBias,value:track.chordBias) }
        }
        var mixes = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, blurMix($0)) })
        var sounds = Dictionary(uniqueKeysWithValues: effectiveTracks.map { ($0.id, $0.internalSettings) })
        var controls: [(UUID, UInt8, Int, Int)] = []
        for wave in motions where wave.enabled {
            var runtime = motionRuntime[wave.id] ?? MotionRuntime()
            let sampled = runtime.sample(wave, elapsed: seconds, bpm: bpm)
            let value = blurWaveValue(sampled, wave: wave)
            motionRuntime[wave.id] = runtime
            motionValues[wave.id] = value
            for target in wave.targets where target.enabled {
                guard let track = tracks.first(where: { $0.id == target.trackID && $0.enabled }) else { continue }
                if wave.followsBlur == true && (track.locked || track.noise.frozen) { continue }
                let mapped = target.map(value)
                if target.kind == .vibe {
                    guard !track.usesPreview, track.profile == target.profile,
                          let parameter = track.profile.vibeParameters.first(where: { $0.cc == target.cc && $0.choices.isEmpty }) else { continue }
                    let raw = Int((mapped * Double(parameter.maximum)).rounded())
                    controls.removeAll { $0.0 == track.id && $0.1 == target.cc }
                    if track.vibeValues[target.cc] != raw {
                        controls.append((track.id, target.cc, raw, parameter.lsb == nil ? 1 : 2))
                    }
                } else {
                    if track.usesPreview {
                        mixes[track.id]?.modulate(target.kind,value:mapped)
                        switch target.kind {
                        case .tone: sounds[track.id]?.tone = mapped
                        case .attack: sounds[track.id]?.attack = mapped
                        case .decay: sounds[track.id]?.decay = mapped
                        case .release: sounds[track.id]?.release = mapped
                        case .level: sounds[track.id]?.level = mapped
                        case .noise: sounds[track.id]?.noiseMix = mapped
                        case .duty: sounds[track.id]?.duty = mapped
                        default: break
                        }
                    }
                    engine.modulate(track.route, kind: target.kind, value: mapped)
                }
            }
        }
        let hasSolo=tracks.contains { $0.enabled && $0.usesPreview && $0.mix.solo }
        for track in tracks {
            var mix=mixes[track.id] ?? track.mix
            if !track.usesPreview || !track.enabled || track.muted || moduleSoloActive || (hasSolo && !track.mix.solo) {mix.level=0}
            preview.setMix(channel:track.previewChannel,mix:mix)
        }
        for track in tracks where track.enabled && track.usesPreview {
            preview.setSound(channel: track.route.channel, settings: sounds[track.id]!, profile: track.profile)
        }
        display.seconds = seconds
        if !motions.isEmpty { display.waveValues = motionValues }
        // At most 16 CC messages per 50 ms globally; keep 14-bit pairs together.
        var budget = 16
        if !controls.isEmpty {
            let start = controlCursor % controls.count
            for offset in 0..<controls.count {
                let control = controls[(start + offset) % controls.count]
                if budget < control.3 { break }
                changeVibe(control.0, cc: control.1, value: control.2, fromAutomation: true)
                budget -= control.3
                controlCursor = (start + offset + 1) % controls.count
                if !running { return }
            }
        }
    }

    func stop(panic: Bool = false) {
        timer?.invalidate()
        timer = nil
        running = false
        playheads = [:]
        display.positions = [:]
        display.essenceMasks = [:]
        display.pendingModules = []
        let clean = engine.stop(panic: panic)
        let channels = Set(tracks.filter(\.usesPreview).map { $0.route.channel })
            .union(moduleRoutes.values.filter { $0.endpoint == PreviewSynth.endpoint }.map(\.channel))
        for channel in channels { _ = preview.send([0xB0 | channel, panic ? 120 : 123, 0]) }
        preview.clearEffects()
        preview.sleepSoon()
        activity.reset()
        if !clean { fault = true }
        if panic && clean { fault = false }
        message = fault ? "Cleanup incomplete. Retry Panic or reset the affected hardware."
            : panic ? "Panic complete." : "Stopped."
    }

    func reset() {
        engine.clearSession()
        fault = false
        message = "Session cleared. Refresh outputs before playing."
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let session = Session()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Use the original artwork for the running Dock tile, rather than the
        // system's compatibility treatment of legacy bundle icons.
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            NSApplication.shared.applicationIconImage = icon
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        session.stop(panic: session.fault)
        guard session.fault else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "MIDI cleanup is incomplete"
        alert.informativeText = "Keep SYNTHPLAYR open to retry Panic, or silence the affected synth from its hardware controls."
        alert.addButton(withTitle: "Keep Open")
        alert.addButton(withTitle: "Quit Anyway")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }
}

struct Player: View {
    @AppState private var sections = VisibleSections()
    @AppState private var showConfiguration = false
    @AppStorage("synthplayr.appearance") private var appearanceName = AppAppearance.aurora.rawValue
    private var appearance: AppAppearance { AppAppearance(rawValue: appearanceName) ?? .aurora }
    @AppState private var page = 0
    @AppState private var visualSettings = VisualizerSettings()
    private var perform: Bool { page == 1 }
    @ObservedObject var session: Session
    private let roots = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("SYNTHPLAYR").font(.system(size: 34, weight: .heavy, design: .monospaced))
                Spacer()
                Toggle("configuration", isOn: $showConfiguration).toggleStyle(.button)
                Picker("layout", selection: $page) { Text("edit").tag(0); Text("perform").tag(1); Text("visualize").tag(2); Text("modules").tag(3) }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 352)
            }
            Text("generative sound playground   /   0.9.0").font(.caption.monospaced()).foregroundColor(.secondary)
            Group {
                HStack {
                    TempoFader(bpm: $session.bpm, range: 35...200)
                    Button("Refresh Outputs", action: refresh)
                }
            }.disabled(session.fault)
            if page != 2 { compositionControls }
            HStack(alignment: .top, spacing: 12) {
                if showConfiguration {
                    ConfigurationSidebar(sections: $sections, appearanceName: $appearanceName, session: session)
                }
                if page == 2 {
                    VisualizerView(session: session, display: session.display, settings: $visualSettings)
                } else if page == 3 {
                    ModulesView(session: session, display: session.display)
                } else {
                GeometryReader { available in
            ScrollView([.horizontal, .vertical]) {
                VStack(spacing: 18) {
                    if sections.algorhythm { AlgorhythmPanel(session: session, display: session.display) }
                    if sections.soundNoise {
                        if perform { PerformanceGlobals(session: session) }
                        else { SoundNoisePanel(session: session) }
                    }
                    if !perform {
                        if sections.chance { ChancePanel(session: session) }
                        if sections.harmony && !session.algorhythm.enabled { HarmonyPanel(session: session, display: session.display) }
                    }
                    if sections.sequencer { TurnSequencer(session: session, display: session.display) }
                    if !perform && sections.turns { TurnsPanel(session: session, display: session.display) }
                    if sections.waves { MotionPanel(session: session) }
                    ForEach($session.tracks) { $track in
                        let id = track.id
                        if perform {
                            PerformanceTrack(track: $track, session: session)
                        } else {
                        TrackStrip(track: $track, outputs: session.outputs,
                                   running: session.running, activity: session.activity, fault: session.fault,
                                   display: session.display, beatMask: track.essenceMask ?? session.algorhythm.beatSettings.part(track)?.mask,
                                   rotate: { value in
                                       if let index = session.tracks.firstIndex(where: { $0.id == id }) {
                                           session.rotate(index, to: value)
                                       }
                                   },
                                   reroll: {
                                       if let index = session.tracks.firstIndex(where: { $0.id == id }) {
                                           session.rerollPitch(index)
                                       }
                                   },
                                   remove: { session.removeTrack(id) },
                                   changeVibe: { cc, value in session.changeVibe(id, cc: cc, value: value) })
                        }
                    }
                    AddInstrumentButtons(session: session)
                        .padding(.vertical, 8)
                }
                .padding(.vertical, 8)
                .frame(width: max(1116, available.size.width), alignment: .topLeading)
            }
                }
            }
            }
            .frame(minHeight: 340, maxHeight: .infinity)
            TransportBar(session: session)
        }
        .padding(22)
        .frame(minWidth: 1160, idealWidth: 1200, minHeight: 590, idealHeight: 720)
        .background {
            AppearanceBackground(appearance: appearance, tracks: session.tracks, running: session.running, activity: session.activity)
                .ignoresSafeArea()
        }
        .environment(\.appAppearance, appearance)
        .tint(appearance.controlTint)
        .preferredColorScheme(appearance == .light ? .light : .dark)
        .onAppear(perform: refresh)
        .alert("Clear the MIDI session?", isPresented: $session.confirmReset) {
            Button("Cancel", role: .cancel) {}
            Button("I silenced the hardware", role: .destructive) { session.reset(); refresh() }
        } message: {
            Text("Power-cycle or silence any affected synth before clearing pending cleanup.")
        }
    }

    private var compositionControls: some View {
        HStack(spacing: 12) {
            GlassGroup {
                HStack(spacing: 6) {
                    Button("You Choose", action: session.choose)
                        .disabled(session.running || session.fault)
                    Button("Capture", action: session.save).disabled(session.fault)
                    Button("Return", action: session.restore)
                        .disabled(session.capture == nil || session.fault)
                }
                .glassButton()
            }
            Button("save session", action: session.saveSessionFile).disabled(session.fault)
            Button("open session", action: session.openSessionFile).disabled(session.fault)
            Spacer()
            Text("Session seed").font(Theme.labelFont).foregroundColor(Theme.engraving)
            TextField("Session seed", value: $session.seed, format: .number)
                .frame(width: 100)
                .disabled(session.running || session.fault)
        }
    }

    func refresh() {
        session.outputs = session.midi.destinations()
        for index in session.tracks.indices where !session.tracks[index].usesPreview
            && !session.outputs.contains(where: { $0.id == session.tracks[index].destination }) {
            session.tracks[index].destination = 0
            session.tracks[index].vibeValues = [:]
        }
        if session.midi.status != 0 {
            session.message = "Core MIDI could not start (\(session.midi.status))."
        } else if session.outputs.isEmpty {
            session.message = "No MIDI outputs found. Connect your synths and refresh, or choose Preview."
        }
    }
}

#if !SYNTHPLAYR_TESTING
@main struct Synthplayr: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            Player(session: delegate.session)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}
#endif
