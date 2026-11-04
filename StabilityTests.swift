import Foundation

enum StabilityChecks {
    static func run() {
        var clock = MusicalClock()
        clock.reset(at: 0, bpm: 120, length: 4)
        clock.advance(1.9); precondition(clock.turns == 0)
        clock.advance(2); precondition(clock.turns == 1)
        clock.configure(bpm: 60, length: 8, at: 3)
        clock.advance(5); precondition(clock.turns == 2 && clock.beatsPerTurn == 8)
        clock.advance(13); precondition(clock.turns == 3)
        clock.advance(12); precondition(clock.turns == 3) // Never rewind on stale observations.
        clock.advance(3613); precondition(clock.turns == 453)
        var event = TurnEvent(); event.every = 4; event.offset = 2
        precondition(!event.due(0) && event.due(2) && event.due(6) && !event.due(4))

        let route = Route(endpoint: 987, channel: 0)
        let lock = NSLock()
        var onsets = 0
        var releases = 0
        let engine = Engine { _, bytes in
            lock.lock(); defer { lock.unlock() }
            if bytes[0] == 0x90 && bytes[2] > 0 { onsets += 1 }
            if bytes[0] == 0x80 { releases += 1 }
            return true
        }
        let start = ProcessInfo.processInfo.systemUptime
        let voice = Voice(route: route, profile: .matriarch, notes: [60], density: 1, gate: 0.5, interval: 0.04, next: start)
        precondition(engine.start([voice]))
        engine.resetClock(bpm: 120, turnLength: 1, at: start)
        engine.startClock()
        // Deliberately block the main thread: the MIDI worker must continue independently.
        Thread.sleep(forTimeInterval: 0.22)
        lock.lock(); let count = onsets; lock.unlock()
        precondition(count >= 3, "Playback depends on the blocked main thread")
        engine.updateMusical(route, notes: [67], interval: 0.02, ring: nil, now: ProcessInfo.processInfo.systemUptime)
        precondition(engine.voices[0].step > 0 && engine.voices[0].notes == [67])
        Thread.sleep(forTimeInterval: 0.06)
        precondition(engine.stop(panic: true))
        lock.lock(); let stoppedCount = onsets; let releaseCount = releases; lock.unlock()
        precondition(releaseCount > 0)
        Thread.sleep(forTimeInterval: 0.06)
        lock.lock(); precondition(onsets == stoppedCount); lock.unlock()

        let session = Session()
        session.engine.resetClock(bpm: 120, turnLength: 4, at: 0)
        session.engine.setClock(bpm: 120, turnLength: 4, at: 8)
        var a = TurnEvent(); a.every = 2; a.action = .chaos; a.amount = 0.2
        var b = a; b.id = UUID(); b.amount = 0.8
        session.turnEvents = [a, b]
        session.processTurns()
        precondition(session.display.turns == 4 && session.chaos == 0.8)
        session.chaos = 0.4
        session.processTurns()
        precondition(session.chaos == 0.4) // No duplicate events on repeated UI polls.
        session.save(); session.turnEvents = []; session.restore()
        precondition(session.turnEvents.count == 2)
        print("PASS: independent clock during UI stalls, live musical updates, stable Stop, turn boundaries, tempo changes, event ordering and capture")
    }
}
