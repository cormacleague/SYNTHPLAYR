import Foundation

enum ModuleChecks {
    static func run() throws {
        checkAudibleSoftwareSolo()
        checkMIDISolo()

        var rhythm = InstrumentModule(.rhythm)
        precondition(rhythm.lanes.map { $0.mask.filter { $0 }.count } == [4, 2, 7])
        let first = rhythm.lanes[0].mask
        rhythm.lanes[0].overrides[0] = false
        rhythm.lanes[0].rotate(to: 1)
        precondition(!rhythm.lanes[0].mask[1] && rhythm.lanes[1].ring.rotation == 4)
        rhythm.locks = Set(rhythm.parameters).subtracting([.pitch])
        var random = PhraseRandom(state: 37)
        rhythm.randomize(.mutate, using: &random)
        precondition(abs(rhythm.lanes[0].note - 36) == 1 && rhythm.lanes[0].ring.hits == 4)
        precondition(first.filter { $0 }.count == 4)

        var ambient = InstrumentModule(.ambient)
        ambient.locks = Set(ambient.parameters).subtracting([.harmony])
        ambient.chordLocks = [0, 1, 2]
        let degrees = ambient.degrees
        ambient.randomize(.regenerate, using: &random)
        precondition(Array(ambient.degrees.prefix(3)) == Array(degrees.prefix(3)) && ambient.degrees[3] != degrees[3])
        let score = ambient.voicings(root: 0, scale: .minor)
        let matriarch = ModuleOutput(software: false, sound: .pad, endpoint: 10, profile: .matriarch)
        let split = ModuleOutput(software: false, sound: .pad, endpoint: 20, profile: .sirin, voice: 3)
        let full = ambient.program(for: matriarch, voicings: score)
        let single = ambient.program(for: split, voicings: score)
        precondition(full.tie && full.notes.allSatisfy { Set($0).count == 4 })
        precondition(zip(single.notes, full.notes).allSatisfy { $0 == [$1[2]] })

        let route = Route(endpoint: 10, channel: 0)
        let second = Route(endpoint: 20, channel: 3)
        var events: [(Route, [UInt8])] = []
        let engine = Engine { route, bytes in events.append((route, bytes)); return true }
        let melody = ModuleProgram(notes: [[60, 64, 67, 71], [60, 65, 69, 72]], beats: 1, tie: true)
        func voice(_ route: Route) -> Voice {
            Voice(route: route, profile: .matriarch, notes: [], density: 1, gate: 0.95, interval: 0.5, next: 0,
                  moduleProgram: melody)
        }
        var a = voice(route)
        let b = voice(second)
        precondition(engine.start([a, b]))
        engine.resetClock(bpm: 120, turnLength: 4, at: 0)
        precondition(engine.tick(0) && events.count == 8)
        precondition(events.filter { $0.0 == route }.map { $0.1[1] } == events.filter { $0.0 == second }.map { $0.1[1] })
        a.moduleProgram?.notes = [[48], [50]]
        precondition(engine.reconcile([a, b]))
        precondition(engine.tick(0.5))
        precondition(!events.contains { $0.1[1] == 48 || $0.1[1] == 50 })
        precondition(events.filter { $0.0 == route && $0.1[1] == 60 }.count == 1) // Common tone stays held.
        precondition(engine.tick(1))
        precondition(events.contains { $0.0 == route && $0.1 == [0x90, 48, 88] })
        a.muted = true
        precondition(engine.reconcile([a, b]) && engine.tick(1.01))
        precondition(events.contains { $0.0 == route && $0.1 == [0x80, 48, 0] })
        let count = events.count
        precondition(engine.reconcile([a]))
        precondition(events.count == count + 4) // Only the removed destination releases.
        precondition(engine.stop())

        let session = Session()
        ambient.outputs = [matriarch, split]
        ambient.outputs[0].uniqueID = 1010
        ambient.outputs[1].uniqueID = 2020
        session.modules = [ambient]
        session.outputs = [Destination(id: 10, name: "A", uniqueID: 1010), Destination(id: 20, name: "B", uniqueID: 2020)]
        session.duplicateModule(ambient.id)
        precondition(session.modules.count == 2 && session.modules[1].outputs.allSatisfy { $0.endpoint == 0 })
        session.moveModule(ambient.id, by: 1)
        let data = try JSONEncoder().encode(session.document())
        let loaded = Session()
        try loaded.loadDocument(SessionDocument.decode(data), outputs: session.outputs)
        precondition(loaded.modules.map(\.id) == session.modules.map(\.id))
        precondition(loaded.modules[1].outputs[0].hardwareEndpoint(in: [Destination(id: 30, name: "A", uniqueID: 1010)]) == 30)
        precondition(loaded.modules[1].chordLocks == ambient.chordLocks)
        print("PASS: module lanes, locks, four-note voicing, split voices, mirrored timing, quantized edits, safe mute/removal and session round-trip")
    }
    private static func checkAudibleSoftwareSolo() {
        let core = PreviewCore(sampleRate: 48000)
        let session = Session(preview: PreviewSynth(core: core))
        session.addModule(.chords)
        session.addModule(.ambient)
        func assign() -> [Voice] {
            let assignment = session.moduleVoices(reserving: [], tracks: session.tracks, endpoints: [], at: 0)
            session.moduleRoutes = assignment.routes
            return assignment.voices
        }
        func renderEnergy() -> Float {
            var samples = [Float](repeating: 0, count: 12000)
            samples.withUnsafeMutableBufferPointer { core.render($0.baseAddress!, frames: $0.count) }
            return samples.suffix(1000).reduce(0) { $0 + abs($1) }
        }

        let first = assign()[0].route
        core.receive([0x90 | first.channel, 60, 96])
        precondition(renderEnergy() > 0.01) // A newly allocated module must be audible.
        session.modules[1].solo = true
        let solo = assign()
        precondition(solo[0].muted && !solo[1].muted)
        precondition(renderEnergy() < 0.0001) // The mix also silences held audio.
        session.modules[1].muted = true
        let mutedSolo = assign()
        precondition(!mutedSolo[0].muted && mutedSolo[1].muted)
        precondition(renderEnergy() > 0.01)
    }

    private static func checkMIDISolo() {
        let session = Session()
        session.outputs = [Destination(id: 10, name: "test")]
        session.tracks[0].enabled = true
        session.tracks[0].destination = 10
        session.addModule(.ambient)
        session.modules[0].outputs = [ModuleOutput(software: false, sound: .pad, endpoint: 10, channel: 2, profile: .matriarch)]
        session.engine = Engine { _, _ in true }
        session.running = true
        session.modules[0].solo = true
        session.updateMotion(at: 0)
        precondition(session.engine.voices.map(\.muted) == [true, false])
        session.modules[0].muted = true
        session.updateMotion(at: 0)
        precondition(session.engine.voices.map(\.muted) == [false, true])
        session.modules[0].muted = false
        session.modules[0].outputs[0].endpoint = 0
        session.updateMotion(at: 0)
        precondition(session.engine.voices.map(\.muted) == [false])
        session.stop()
    }

}
