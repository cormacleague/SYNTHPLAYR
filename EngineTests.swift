import Foundation

@main enum EngineTests {
    static func main() {
        microbuildChecks()
        essenceChecks()
        let a = Route(endpoint: 100, channel: 0)
        let b = Route(endpoint: 200, channel: 15)
        let c = Route(endpoint: 100, channel: 1)
        var events: [Route: [[UInt8]]] = [:]
        var failing: Route?
        let engine = Engine { route, bytes in
            events[route, default: []].append(bytes)
            return route != failing
        }

        func voice(_ route: Route, _ profile: Profile, _ note: Int,
                   density: Double = 1) -> Voice {
            Voice(route: route, profile: profile, notes: [note], density: density,
                  gate: 0.5, interval: 1, next: 0)
        }

        let first = voice(a, .matriarch, 60)
        let second = voice(b, .phase8, 43)
        let third = voice(c, .sirin, 36)
        precondition(!engine.start([]))
        precondition(!engine.start([first, first]))
        precondition(engine.start([first, second, third]))
        precondition(engine.tick(0))
        precondition(events[a] == [[0x90, 60, 88]])
        precondition(events[b] == [[0x9F, 43, 88]])
        precondition(events[c] == [[0x91, 36, 88]])
        precondition(engine.tick(0.5))
        precondition(events[a]?.last == [0x80, 60, 0])
        precondition(events[b]?.last == [0x9F, 43, 0])
        precondition(engine.tick(1))
        precondition(engine.stop())
        precondition(events[c]?.last == [0x81, 36, 0])
        let stopped = events
        precondition(engine.tick(99) && events == stopped)
        precondition(engine.stop(panic: true))
        precondition(events[b]?.suffix(2) == [[0xBF, 123, 0], [0xBF, 120, 0]])
        precondition(events[a]?.suffix(3) == [[0xB0, 64, 0], [0xB0, 123, 0], [0xB0, 120, 0]])

        precondition(engine.start([first, second]))
        precondition(engine.tick(0))
        failing = a
        precondition(!engine.tick(0.5))
        precondition(!engine.stop(panic: true))
        precondition(events[b]?.suffix(3) == [[0x9F, 43, 0], [0xBF, 123, 0], [0xBF, 120, 0]])
        precondition(!engine.start([second]))
        failing = nil
        precondition(engine.stop(panic: true))
        precondition(events[a]?.suffix(4) == [[0x80, 60, 0], [0xB0, 64, 0], [0xB0, 123, 0], [0xB0, 120, 0]])

        precondition(engine.start([first]))
        failing = a
        precondition(!engine.tick(0)) // uncertain Note On delivery
        failing = nil
        precondition(engine.stop())
        precondition(events[a]?.last == [0x80, 60, 0])
        precondition(engine.start([voice(a, .sirin, 36, density: 0)]))
        let silent = events
        precondition(engine.tick(0) && engine.stop() && events == silent)

        precondition(Voice.pool(.phase8, transposed: false, low: 0, high: 127,
                                root: 7, scale: .minor) == Array(36...43))
        precondition(Voice.pool(.phase8, transposed: true, low: 0, high: 127,
                                root: 7, scale: .minor) == Array(60...67))
        precondition(Voice.pool(.sirin, transposed: false, low: 36, high: 43,
                                root: 0, scale: .minor) == [36, 38, 39, 41, 43])
        precondition(Voice.pool(.sirin, transposed: false, low: 60, high: 40,
                                root: 0, scale: .minor).isEmpty)

        for steps in 1...32 {
            for hits in 0...steps {
                let ring = Ring(steps: steps, hits: hits, rotation: 0)
                let rotated = Ring(steps: steps, hits: hits, rotation: steps - 1)
                let positions = (0..<steps).filter(ring.contains)
                precondition(positions.count == hits)
                precondition((0..<steps).filter(rotated.contains).count == hits)
                precondition(positions.allSatisfy { rotated.contains(($0 + steps - 1) % steps) })
                let gaps = zip(positions, positions.dropFirst() + [steps]).map { $1 - $0 }
                if let smallest = gaps.min(), let largest = gaps.max() {
                    precondition(largest - smallest <= 1)
                }
            }
        }

        struct Hit: Equatable {
            let step: Int
            let note: UInt8
        }

        func phrase(pitchSeed: UInt64) -> [Hit] {
            var hits: [Hit] = []
            var step = 0
            let playback = Engine { _, bytes in
                if bytes[0] == 0x90 { hits.append(Hit(step: step, note: bytes[1])) }
                return true
            }
            let part = Voice(route: a, profile: .matriarch, notes: [60, 62, 64],
                             density: 0.5, gate: 0.5, interval: 1, next: 0,
                             ring: Ring(steps: 16, hits: 7, rotation: 2),
                             random: PhraseRandom(state: 42),
                             pitchRandom: PhraseRandom(state: pitchSeed))
            precondition(playback.start([part]))
            for position in 0..<64 {
                step = position
                precondition(playback.tick(Double(step)))
            }
            precondition(playback.stop())
            return hits
        }

        let firstPhrase = phrase(pitchSeed: 1)
        let rerolled = phrase(pitchSeed: 2)
        precondition(!firstPhrase.isEmpty && firstPhrase == phrase(pitchSeed: 1))
        precondition(firstPhrase != rerolled)
        precondition(firstPhrase.map(\.step) == rerolled.map(\.step))
        print("PASS: Euclidean counts, spacing, rotation and seeded replay")

        // Late timers skip overdue steps without accumulating timing drift.
        var scheduledHits = 0
        let scheduled = Engine { _, bytes in
            if bytes[0] == 0x90 { scheduledHits += 1 }
            return true
        }
        precondition(scheduled.start([Voice(route: a, profile: .matriarch, notes: [60],
            density: 1, gate: 0.5, interval: 1, next: 0,
            ring: Ring(steps: 4, hits: 1, rotation: 0))]))
        precondition(scheduled.tick(0) && scheduledHits == 1)
        precondition(scheduled.tick(3.25) && scheduledHits == 1)
        precondition(scheduled.voices[0].step == 4 && scheduled.voices[0].next == 4)
        scheduled.rotate(a, to: 1)
        precondition(scheduled.tick(4) && scheduledHits == 1)
        precondition(scheduled.tick(5) && scheduledHits == 2)
        precondition(scheduled.stop())
        for scale in Scale.allCases {
            let notes = Voice.pool(.matriarch, transposed: false, low: 48, high: 72,
                                   root: 2, scale: scale)
            precondition(!notes.isEmpty)
            precondition(notes.allSatisfy { scale.degrees.contains(($0 - 2 + 12) % 12) })
        }
        print("PASS: late-tick scheduling, live ring rotation, and scale library")

        let activity = NoteActivity()
        precondition(activity.level(a, at: 0) == 0)
        activity.observe(a, [0x90, 60, 88], at: 1)
        precondition(activity.level(a, at: 50) == 1 && activity.level(b, at: 50) == 0)
        activity.observe(a, [0xB0, 123, 0], at: 2)
        precondition(activity.level(a, at: 50) == 1)
        activity.observe(a, [0x90, 60, 0], at: 2) // Phase8 release: Note On, velocity 0.
        precondition(activity.level(a, at: 2.125, fade: 0.25) == 0.5)
        precondition(activity.level(a, at: 3, fade: 0.25) == 0)
        activity.observe(b, [0x9F, 43, 88], at: 3)
        activity.observe(b, [0x8F, 43, 0], at: 4)
        precondition(activity.level(b, at: 4) == 1)
        precondition(activity.recentOnsets(a, limit: 4) == [NoteOnset(note: 60, time: 1)])
        precondition(activity.recentOnsets(b, limit: 4) == [NoteOnset(note: 43, time: 3)])
        for note in 0..<20 { activity.observe(c, [0x91, UInt8(note), 88], at: Double(note)) }
        activity.observe(c, [0x91, 5, 0], at: 30) // A release is not a new note.
        precondition(activity.recentOnsets(c, limit: 2) == [NoteOnset(note: 18, time: 18),
                                                            NoteOnset(note: 19, time: 19)])
        activity.reset()
        precondition(activity.level(b, at: 4) == 0)
        precondition(activity.recentOnsets(c, limit: 2).isEmpty)
        testPreview()
        print("PASS: independent routes, duplicate guard, releases, Stop, Panic, failure retry, note pools, note activity, and preview synth")
    }

    static func testPreview() {
        let rate = 48000.0
        func render(_ core: PreviewCore, seconds: Double) -> [Float] {
            var samples = [Float](repeating: 0, count: Int(rate * seconds))
            // Split into device-sized buffers, as the audio thread would.
            for start in stride(from: 0, to: samples.count, by: 512) {
                let frames = min(512, samples.count - start)
                samples.withUnsafeMutableBufferPointer {
                    core.render($0.baseAddress! + start, frames: frames)
                }
            }
            return samples
        }
        func peak(_ samples: [Float]) -> Float { samples.map(abs).max() ?? 0 }
        func risingCrossings(_ samples: [Float]) -> Int {
            zip(samples, samples.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        }
        func synth(_ profile: Profile, notes: [Int] = [], root: Int = 0, scale: Scale = .minor) -> PreviewCore {
            let core = PreviewCore(sampleRate: rate)
            core.configure(channel: 0, profile: profile, notes: notes, root: root, scale: scale)
            return core
        }

        let quiet = synth(.matriarch)
        precondition(peak(render(quiet, seconds: 0.1)) == 0)

        // Pitch, level, and the release of a matching note.
        let lead = synth(.matriarch)
        lead.receive([0x90, 69, 88])
        let held = render(lead, seconds: 1)
        precondition(abs(risingCrossings(held) - 440) <= 2)
        precondition(peak(held) > 0.05 && peak(held) <= 1)
        lead.receive([0x80, 60, 0]) // A different note must not release it.
        precondition(peak(render(lead, seconds: 0.5)) > 0.05)
        lead.receive([0x80, 69, 0])
        _ = render(lead, seconds: 0.5)
        precondition(peak(render(lead, seconds: 0.1)) == 0)

        // Notes on other channels stay independent, and velocity 0 is a release.
        let split = synth(.sirin)
        split.configure(channel: 2, profile: .matriarch, notes: [], root: 0, scale: .minor)
        split.receive([0x90, 40, 88])
        split.receive([0x92, 64, 88])
        _ = render(split, seconds: 0.05)
        split.receive([0x90, 40, 0])
        _ = render(split, seconds: 0.5)
        precondition(peak(render(split, seconds: 0.1)) > 0.02)
        split.receive([0xB2, 123, 0]) // All Notes Off rings out through its release.
        precondition(peak(render(split, seconds: 0.02)) > 0.01)
        _ = render(split, seconds: 0.5)
        precondition(peak(render(split, seconds: 0.1)) == 0)

        // All Sound Off is close to immediate even when a note starts in the same buffer.
        let panic = synth(.matriarch)
        panic.receive([0x90, 60, 88])
        panic.receive([0xB0, 120, 0])
        _ = render(panic, seconds: 0.03)
        precondition(peak(render(panic, seconds: 0.1)) == 0)

        // The next note works after All Sound Off.
        panic.receive([0x90, 60, 88])
        precondition(peak(render(panic, seconds: 0.1)) > 0.05)

        // Phase8 slots follow the session's key and scale, and the bell rings out after release.
        precondition(PreviewCore.slotPitches(root: 0, scale: .minor) == [60, 62, 63, 65, 67, 68, 70, 72])
        precondition(PreviewCore.slotPitches(root: 2, scale: .pentatonic) == [62, 65, 67, 69, 72, 74, 77, 79])
        let low = synth(.phase8, notes: Array(36...43), root: 9)
        low.receive([0x90, 36, 88]) // Slot 1 in A minor is A above middle C, not MIDI 36.
        let bell = render(low, seconds: 0.05)
        precondition(abs(risingCrossings(bell) - 22) <= 2) // 440 Hz for 50 ms.
        low.receive([0x90, 36, 0])
        precondition(peak(render(low, seconds: 0.05)) > 0.02)
        _ = render(low, seconds: 1.7) // The envelope ends 80 dB down, which takes 1.6 s here.
        precondition(peak(render(low, seconds: 0.1)) == 0)
    }
}

extension EngineTests {
    static func microbuildChecks() {
        let route = Route(endpoint: 555, channel: 3)
        var messages: [[UInt8]] = []
        var active: Set<Int> = []
        var maximum = 0
        var failRelease = false
        let engine = Engine { _, bytes in
            messages.append(bytes)
            if bytes[0] & 0xF0 == 0x80 {
                if failRelease { return false }
                active.remove(Int(bytes[1]))
            }
            if bytes[0] & 0xF0 == 0x90 && bytes[2] > 0 { active.insert(Int(bytes[1])); maximum = max(maximum,active.count) }
            return true
        }
        var c = DanceSettings(); c.family = .modalDance; c.mode = .bayati
        c.microtonal = true; c.bendReady = true; c.ornament = 1; c.bend = 1; c.response = 0
        engine.installDance([route:c],root:0)
        engine.resetClock(bpm:120,turnLength:4,at:0)
        precondition(engine.start([Voice(route:route,profile:.sirin,notes:Array(48...84),density:1,gate:0.5,interval:0.125,next:0)]))
        for i in 0...1000 { precondition(engine.tick(Double(i)/250)) }
        precondition(maximum == 1 && messages.contains { $0[0] == 0xE3 && $0 != [0xE3,0,64] })
        engine.installDance([:],root:0)
        precondition(engine.tick(4.01) && active.isEmpty)
        precondition(messages.last == [0xE3,0,64] || messages.last?[0] == 0x83)
        precondition(engine.stop(panic:true))
        // Failure keeps held-note ownership for a later panic retry.
        engine.installDance([route:c],root:0)
        engine.resetClock(bpm:120,turnLength:4,at:0)
        precondition(engine.start([Voice(route:route,profile:.sirin,notes:[60,62],density:1,gate:0.5,interval:0.125,next:0)]))
        precondition(engine.tick(0)); failRelease = true
        precondition(!engine.stop()); failRelease = false
        precondition(engine.stop(panic:true) && active.isEmpty)
        // Slot instruments never receive channel bends, even with microtonality enabled.
        messages=[]; maximum=0
        c.part = .percussion
        engine.installDance([route:c],root:0); engine.resetClock(bpm:120,turnLength:4,at:0)
        precondition(engine.start([Voice(route:route,profile:.phase8,notes:Array(36...43),density:1,gate:0.5,interval:0.125,next:0)]))
        for i in 0...500 { precondition(engine.tick(Double(i)/250)) }
        precondition(!messages.contains { $0[0] & 0xF0 == 0xE0 })
        precondition(messages.filter { $0[0] & 0xF0 == 0x90 }.allSatisfy { (36...43).contains(Int($0[1])) })
        precondition(engine.stop())
        // Shared C/E/G remain untouched across Cmaj7 -> Am7, even beyond gate expiry.
        messages=[]; active=[]; maximum=0
        engine.installDance([:],root:0); engine.resetClock(bpm:60,turnLength:4,at:0)
        var h=HarmonySettings(); h.enabled=true; h.unit = .beats
        h.steps=[ProgressionStep(symbol:"Cmaj7",duration:1),ProgressionStep(symbol:"Am7",duration:1)]
        precondition(engine.start([Voice(route:route,profile:.matriarch,notes:Array(48...72),density:1,gate:0.1,interval:1,next:0)]))
        engine.installHarmony(try! h.plan(key:0,scale:.major), configs:[route:HarmonyVoiceConfig(role:.chords,bias:1,low:48,high:72,maximumNotes:4,holdCommon:true,newNotes:1)])
        precondition(engine.tick(0)); let old=active
        let count=messages.count
        precondition(engine.tick(0.5) && messages.count == count)
        precondition(engine.tick(1)); let shared=old.intersection(active)
        precondition(!shared.isEmpty && maximum <= 4)
        precondition(!messages.dropFirst(count).contains { shared.contains(Int($0[1])) && [0x80,0x90].contains($0[0] & 0xF0) })
        precondition(messages.dropFirst(count).filter { $0[0] & 0xF0 == 0x90 }.count <= 1)
        precondition(engine.stop() && active.isEmpty)
        precondition(Set(DanceStyle.allCases.map { $0.rhythm }).count == 5)
        print("PASS: modal dance monophony, bends, slot fallback, live off, failed release retry and common-tone continuity")
    }
}

extension EngineTests {
    static func essenceChecks() {
        let route=Route(endpoint:901,channel:0)
        func render(_ family:DanceFamily) -> [[UInt8]] {
            var sent:[[UInt8]]=[]
            let e=Engine { _,b in sent.append(b);return true }
            var c=DanceSettings();c.family=family;c.response=0;c.variation=0;c.ornament=0;c.complexity=0.5
            e.installDance([route:c],root:0);e.resetClock(bpm:120,turnLength:4,at:0)
            precondition(e.start([Voice(route:route,profile:.sirin,notes:Array(36...84),density:1,gate:0.5,interval:0.125,next:0,pitchRandom:PhraseRandom(state:9))]))
            for i in 0...2000 { precondition(e.tick(Double(i)/250)) }
            let voice=e.voices[0]
            precondition(voice.step == 65 && voice.essenceMask?.count == family.rhythm(c.style).count)
            e.configure(route,density:1,gate:0.5,noise:NoiseSettings(),chaos:0,muted:true)
            precondition(e.tick(8.13))
            let mutedStep=e.voices[0].step;let count=sent.count
            precondition(e.tick(8.5) && e.voices[0].step > mutedStep && sent.count == count)
            precondition(e.stop())
            return sent.filter { $0[0] == 0x90 && $0[2] > 0 }
        }
        let families:[DanceFamily]=[.whimsy,.aquatic,.jungle,.lullaby,.modalDrone]
        let signatures=families.map(render)
        for (i,family) in families.enumerated() { precondition(!signatures[i].isEmpty && signatures[i] == render(family)) }
        precondition(Set(signatures.map { $0.description }).count == families.count)
        print("PASS: distinct seeded essence phrases, cycle lengths and playheads advancing through rests/mute")
    }
}
