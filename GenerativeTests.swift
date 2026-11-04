import Foundation

enum GenerativeChecks {
    static func run() {
        for kind in ChanceKind.allCases {
            var settings = NoiseSettings(); settings.kind = kind
            func sequence() -> [Int] {
                var state = ChanceState(); var rng = PhraseRandom(state: 777)
                return (0..<128).map { _ in state.pick(count: 8, settings: settings, random: &rng) }
            }
            let values = sequence()
            precondition(values == sequence() && values.allSatisfy { (0..<8).contains($0) })
            if kind == .bag {
                for offset in stride(from: 0, to: 128, by: 8) { precondition(Set(values[offset..<offset + 8]).count == 8) }
            }
        }
        var rng = PhraseRandom(state: 42)
        for _ in 0..<100 { precondition(ChanceState.weighted([0, 0, 9, 0], random: &rng) == 2) }
        for shape in MotionShape.allCases {
            var wave = MotionWave(); wave.shape = shape
            for slope in [0.0, 0.2, 0.5, 1] {
                wave.slope = slope
                for t in stride(from: 0.0, through: 10, by: 0.013) {
                    let value = wave.raw(cycle: t)
                    precondition(value.isFinite && (0...1).contains(value))
                }
            }
        }
        let wave = MotionWave()
        var inverted = wave; inverted.phase = 0.5
        for t in stride(from: 0.0, through: 2, by: 0.05) {
            precondition(abs(wave.raw(cycle: t) + inverted.raw(cycle: t) - 1) < 0.00001)
        }
        var smoothed = wave; smoothed.shape = .square; smoothed.smoothing = 1
        var runtime = MotionRuntime()
        _ = runtime.sample(smoothed, elapsed: 0, bpm: 120)
        let value = runtime.sample(smoothed, elapsed: 2.1, bpm: 120)
        precondition(value > 0 && value < 1)
        var target = MotionTarget(trackID: UUID()); target.minimum = 0.8; target.maximum = 0.2
        precondition(abs(target.map(0) - 0.2) < 0.00001)
        target.inverted = true
        precondition(abs(target.map(0) - 0.8) < 0.00001)
        target.depth = 0
        precondition(abs(target.map(1) - 0.5) < 0.00001)
        let route = Route(endpoint: 1, channel: 0)
        var notes: [Int] = []
        let engine = Engine { _, bytes in
            if bytes[0] == 0x90 && bytes[2] > 0 { notes.append(Int(bytes[1])) }
            return true
        }
        var voice = Voice(route: route, profile: .matriarch, notes: [60, 62, 64, 65, 67], density: 1, gate: 0.5, interval: 1, next: 0)
        var noise = NoiseSettings(); noise.frozen = true; noise.outside = 1
        voice.noise = noise; voice.chaos = 1
        precondition(engine.start([voice]))
        for t in 0..<16 { precondition(engine.tick(Double(t))) }
        precondition(Array(notes.prefix(8)) == Array(notes.suffix(8)))
        precondition(Set(notes).isSubset(of: Set(voice.notes)))
        precondition(engine.stop(panic: true))
        let count = notes.count
        precondition(engine.tick(100) && notes.count == count)
        let session = Session()
        session.tracks[0].enabled = true
        session.tracks[0].destination = 100
        session.outputs = [Destination(id: 100, name: "Test")]
        var sent: [[UInt8]] = []
        session.sendControl = { _, bytes in sent.append(bytes); return true }
        session.running = true
        for cc in [UInt8(1), 3, 9, 5, 12, 13, 16, 17, 18] {
            var mod = MotionWave()
            var destination = MotionTarget(trackID: session.tracks[0].id)
            destination.kind = .vibe; destination.cc = cc
            mod.targets = [destination]
            session.motions.append(mod)
        }
        session.updateMotion(at: 0)
        precondition(sent.count <= 16 && sent.count > 0 && sent.count % 2 == 0)
        session.updateMotion(at: 0.05)
        precondition(session.tracks[0].vibeValues.count == 9)
        session.stop()
        let before = sent.count
        session.motions[0].targets[0].profile = .sirin
        session.motions = [session.motions[0]]
        session.running = true
        session.updateMotion(at: 1)
        precondition(sent.count == before)
        session.stop()
        session.addDrumKit()
        precondition(session.tracks.suffix(3).map { $0.internalSettings.sound } == [.kick, .snare, .hat])
        precondition(Set(session.tracks.map(\.route)).count == session.tracks.count)
        session.motions = []
        session.addMotion()
        session.motions[0].trigger = session.tracks[1].id
        let source = Voice(route: session.tracks[1].route, profile: .matriarch, notes: [60], density: 1, gate: 0.5, interval: 1, next: 0)
        precondition(session.engine.start([source]))
        precondition(session.engine.tick(0))
        session.handleHits(at: 4)
        precondition(session.motionRuntime[session.motions[0].id]?.resetAt == 4)
        session.stop()
        session.chaos = 0.77; session.save()
        session.chaos = 0; session.motions = []; session.restore()
        precondition(session.chaos == 0.77 && session.motions.count == 1)
        let frozen = session.tracks[0].noise.motif
        session.tracks[0].noise.frozen = true
        session.roll(wheel: true)
        precondition(session.tracks[0].noise.motif == frozen)
        testAudio()
        print("PASS: generators, frozen motifs, waves, phase, smoothing, CC budget, cross-track triggers, capture, internal synths and drums")
    }
    static func testAudio() {
        func render(_ core: PreviewCore, _ count: Int) -> [Float] {
            var output = [Float](repeating: 0, count: count)
            output.withUnsafeMutableBufferPointer { pointer in
                for start in stride(from: 0, to: count, by: 256) {
                    core.render(pointer.baseAddress! + start, frames: min(256, count - start))
                }
            }
            return output
        }
        func peak(_ samples: [Float]) -> Float { samples.map(abs).max() ?? 0 }
        for sound in InternalSound.allCases {
            let core = PreviewCore(sampleRate: 48000)
            var settings = InternalSettings(); settings.sound = sound
            settings.tone = sound.percussion ? 0.9 : 0.5
            core.configure(channel: 0, profile: .matriarch, notes: [60], root: 0, scale: .minor)
            core.setSound(channel: 0, settings: settings, profile: .matriarch)
            core.receive([0x90, 60, 100])
            let samples = render(core, 24000)
            precondition(samples.allSatisfy { $0.isFinite && abs($0) <= 1 })
            precondition(peak(samples) > 0.001, "Silent instrument: \(sound)")
            core.receive([0xB0, 120, 0]); _ = render(core, 4800)
            precondition(peak(render(core, 4800)) == 0, "Panic failed: \(sound)")
        }
        let core = PreviewCore(sampleRate: 48000)
        var settings = InternalSettings(); settings.sound = .snare; settings.tone = 0.9
        core.setSound(channel: 0, settings: settings, profile: .matriarch)
        core.receive([0x90, 60, 100]); _ = render(core, 128)
        core.receive([0x80, 60, 0])
        precondition(peak(render(core, 4000)) > 0.001)
        _ = render(core, 144000)
        precondition(peak(render(core, 4800)) == 0)
    }
}
