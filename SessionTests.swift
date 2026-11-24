import Foundation

@main struct SessionTests {
    static func main() {
        try! BeatMixerChecks.run()
        try! ModuleChecks.run()

        GenerativeChecks.run()
        StabilityChecks.run()
        LiveTrackChecks.run()
        try! AlgorhythmChecks.run()
        try! HarmonyChecks.run()
        try! ChanceChecks.run()
        var switching = Track(.sirin, density: 0.75, division: 2, previewChannel: 7)
        switching.destination = 123
        switching.channel = 4
        switching.internalSettings.sound = .pad
        let switchingID = switching.id
        switching.selectSoftware(true)
        precondition(switching.usesPreview && switching.displayName == "Soft pad")
        precondition(switching.route.channel == 7 && switching.id == switchingID)
        switching.selectSoftware(false)
        precondition(!switching.usesPreview && switching.destination == 0)
        precondition(switching.profile == .sirin && switching.channel == 4 && switching.id == switchingID)
        switching.destination = 456
        switching.selectSoftware(false)
        precondition(switching.destination == 456) // Re-selecting MIDI must not clear its output.
        switching.selectSoftware(true)
        precondition(switching.internalSettings.sound == .pad)
        print("PASS: same-track Software/MIDI transitions, voice preservation and idempotent selection")
        let session = Session()
        precondition(session.tracks.count == 1)
        session.addTrack()
        session.addTrack()
        session.tracks[1].profile = .sirin
        session.tracks[2].profile = .phase8
        for index in session.tracks.indices {
            session.tracks[index].destination = PreviewSynth.endpoint
        }
        let routes = session.tracks.map(\.route)
        precondition(Set(routes).count == 3)
        // The hardware channel must never collapse the three preview voices.
        session.tracks[1].channel = 12
        precondition(session.tracks[1].route == routes[1])

        session.tracks[0].locked = true
        session.tracks[0].ring = Ring(steps: 11, hits: 3, rotation: 2)
        let lockedSeed = session.tracks[0].pitchSeed
        session.choose()
        precondition(session.tracks[0].ring == Ring(steps: 11, hits: 3, rotation: 2))
        precondition(session.tracks[0].pitchSeed == lockedSeed)
        precondition(session.tracks.map(\.route) == routes)
        precondition(session.tracks[1].channel == 12)
        session.rerollPitch(0)
        precondition(session.tracks[0].pitchSeed == lockedSeed)

        session.tracks[1].low = 40
        session.tracks[1].high = 55
        session.save()
        let saved = session.capture!
        session.tracks[1].pitchSeed &+= 1
        session.tracks[1].destination = 0
        session.tracks[1].profile = .phase8
        session.tracks[1].low = 36
        session.tracks[1].high = 43
        session.tracks[0].ring.rotation = 7
        session.bpm = 199
        session.root = 11
        session.scale = .chromatic
        session.seed = 0
        session.restore()
        precondition(session.tracks.map(\.route) == routes)
        precondition(session.tracks.map(\.pitchSeed) == saved.tracks.map(\.pitchSeed))
        precondition(session.tracks.map(\.ring) == saved.tracks.map(\.ring))
        precondition(session.tracks[1].profile == .sirin)
        precondition(session.tracks[1].low == 40 && session.tracks[1].high == 55)
        precondition(session.bpm == saved.bpm && session.root == saved.root)
        precondition(session.scale == saved.scale && session.seed == saved.seed)

        // Live rotation must address the preview route, not the hardware channel.
        session.engine = Engine { _, _ in true }
        precondition(session.engine.start([Voice(route: routes[1], profile: .sirin, notes: [48],
            density: 1, gate: 0.5, interval: 1, next: 0, ring: Ring())]))
        session.tracks[1].enabled = true
        session.rotate(1, to: 4)
        precondition(session.engine.voices[0].ring?.rotation == 4)
        precondition(session.tracks[1].ring.rotation == 4)
        precondition(session.engine.stop())
        // Removing a middle track preserves IDs, preview routes and seeds of the survivors.
        let survivor = session.tracks[2]
        session.removeTrack(session.tracks[1].id)
        precondition(session.tracks.count == 2)
        precondition(session.tracks[1].id == survivor.id && session.tracks[1].route == survivor.route)
        precondition(session.tracks[1].pitchSeed == survivor.pitchSeed)
        session.addTrack()
        precondition(Set(session.tracks.map(\.previewChannel)).count == 3)
        for _ in 0..<20 { session.addTrack() }
        precondition(session.tracks.count == 16)
        precondition(Set(session.tracks.map(\.previewChannel)).count == 16)
        for track in session.tracks { session.removeTrack(track.id) }
        precondition(session.tracks.isEmpty)
        session.addTrack()
        precondition(session.tracks.count == 1 && session.tracks[0].previewChannel == 0)

        // Removal during playback releases the note before dropping its track.
        let removalID = session.tracks[0].id
        let removalRoute = session.tracks[0].route
        var removalEvents: [[UInt8]] = []
        session.engine = Engine { _, bytes in removalEvents.append(bytes); return true }
        precondition(session.engine.start([Voice(route: removalRoute, profile: .matriarch,
            notes: [60], density: 1, gate: 0.9, interval: 1, next: 0)]))
        precondition(session.engine.tick(0))
        session.running = true
        session.removeTrack(removalID)
        precondition(session.tracks.isEmpty && session.running)
        precondition(removalEvents == [[0x90, 60, 88], [0x80, 60, 0]])
        session.stop()
        session.addTrack()

        let controlID = session.tracks[0].id
        session.tracks[0].destination = 501
        session.tracks[0].channel = 16
        session.outputs = [Destination(id: 501, name: "Test output")]
        var sent: [[UInt8]] = []
        session.sendControl = { route, bytes in
            precondition(route == Route(endpoint: 501, channel: 15))
            sent.append(bytes)
            return true
        }
        // 14-bit delay control must send MSB then LSB on the selected route.
        session.changeVibe(controlID, cc: 12, value: 8193)
        precondition(sent == [[0xBF, 12, 64], [0xBF, 44, 1]])
        session.changeVibe(controlID, cc: 12, value: 8193)
        precondition(sent.count == 2)
        session.changeVibe(controlID, cc: 12, value: 16384)
        session.changeVibe(controlID, cc: 74, value: 64)
        session.changeVibe(controlID, cc: 88, value: 50)
        precondition(sent.count == 2)
        session.tracks[0].destination = PreviewSynth.endpoint
        session.changeVibe(controlID, cc: 12, value: 99)
        precondition(sent.count == 2)
        session.tracks[0].destination = 501
        session.tracks[0].profile = .sirin
        session.tracks[0].vibeValues = [:]
        session.changeVibe(controlID, cc: 19, value: 100)
        precondition(sent.last == [0xBF, 19, 100])
        session.save()
        let beforeRestore = sent.count
        session.restore()
        precondition(sent.count == beforeRestore && session.tracks[0].vibeValues.isEmpty)
        session.sendControl = { _, _ in false }
        session.changeVibe(controlID, cc: 19, value: 12)
        precondition(session.tracks[0].vibeValues[19] == nil)

        for profile in Profile.allCases {
            let parameters = profile.vibeParameters
            precondition(Set(parameters.map(\.cc)).count == parameters.count)
            for parameter in parameters {
                precondition(parameter.messages(channel: 16, value: 0) == nil)
                precondition(parameter.messages(channel: 0, value: -1) == nil)
                precondition(parameter.messages(channel: 0, value: parameter.maximum + 1) == nil)
            }
        }
        let phaseMode = Profile.phase8.vibeParameters.first { $0.cc == 92 }!
        precondition(phaseMode.messages(channel: 1, value: 64) == [[0xB1, 92, 64]])
        precondition(phaseMode.messages(channel: 1, value: 65) == nil)

        // A failed note release prevents removal, keeping the route available for cleanup.
        session.engine = Engine { _, bytes in bytes[0] & 0xF0 != 0x80 }
        precondition(session.engine.start([Voice(route: session.tracks[0].route, profile: .sirin,
            notes: [36], density: 1, gate: 0.9, interval: 1, next: 0)]))
        precondition(session.engine.tick(0))
        session.running = true
        session.removeTrack(controlID)
        precondition(session.fault && session.tracks.count == 1)
        print("PASS: dynamic tracks, safe removal, unique preview slots, Vibes routing, encodings and failures")
        print("PASS: preview routes, track locks, Capture/Return settings and seeds, and live rotation")
    }
}
