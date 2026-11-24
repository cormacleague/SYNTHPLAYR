import Foundation
import AppKit
import UniformTypeIdentifiers

struct SessionDocument: Codable {
    struct Binding: Codable {
        var trackID: UUID
        var uniqueID: Int32
    }
    var formatVersion = 1
    var appVersion = "0.9.0"
    var snapshot: Session.Snapshot
    var hardwareBindings: [Binding] = []

    func validate() throws {
        func check(_ valid: Bool, _ reason: String) throws { if !valid { throw HarmonyError.file("Invalid session: " + reason) } }
        func normalized(_ values: [Double]) -> Bool { values.allSatisfy { $0.isFinite && (0...1).contains($0) } }
        let s = snapshot
        try check(formatVersion == 1, "unsupported format version")
        try check(s.bpm.isFinite && (35...200).contains(s.bpm) && (0...11).contains(s.root), "tempo/key")
        try check((0...999999).contains(s.seed) && normalized([s.chaos]), "seed/randomness")
        try check([4,6,8,10,12,20].contains(s.diceSides) && ["Pitch","Rhythm","Vibes","All"].contains(s.rollScope), "dice")
        try check(s.tracks.count <= 16 && Set(s.tracks.map(\.id)).count == s.tracks.count, "track identities")
        try check(Set(s.tracks.map(\.previewChannel)).count == s.tracks.count, "internal voice allocation")
        for t in s.tracks {
            try check(t.previewChannel < 16 && (1...16).contains(t.channel), "MIDI channel")
            try check((0...127).contains(t.low) && (t.low...127).contains(t.high) && [1,2,4].contains(t.division), "pitch range/subdivision")
            try check((1...32).contains(t.ring.steps) && (0...t.ring.steps).contains(t.ring.hits) && (0..<t.ring.steps).contains(t.ring.rotation), "ring")
            try check(normalized([t.density,t.chordBias]) && (0.05...0.95).contains(t.gate), "track parameters")
            if let d=t.dance {
                try check(normalized(d.values) && (2...8).contains(d.phrase) && (1...12).contains(d.bendRange), "dance settings")
            }
            try check(t.newNotes.map { (1...3).contains($0) } ?? true, "common-tone articulation")
            let n=t.noise
            try check(normalized([n.pitch,n.rhythm,n.velocity,n.vibes,n.outside,n.spread,n.center]), "noise amounts")
            try check(n.motif.count == 8 && n.motif.allSatisfy { (0...15).contains($0) }, "motif")
            try check(n.weights.count == 8 && n.weights.allSatisfy { $0.isFinite && (0...10).contains($0) }, "weights")
            try check(normalized(t.mix.values), "mixer/effects")
            let a=t.internalSettings
            try check(normalized([a.tone,a.attack,a.decay,a.release,a.level,a.noiseMix,a.duty]), "internal sound")
        }
        let ids=Set(s.tracks.map(\.id))
        try check(hardwareBindings.count <= 16 && Set(hardwareBindings.map(\.trackID)).count == hardwareBindings.count && hardwareBindings.allSatisfy { ids.contains($0.trackID) }, "hardware bindings")
        try check(s.masterTrack.map { ids.contains($0) } ?? true, "master track")
        try check(s.rollSource.map { ids.contains($0) } ?? true, "roll source")
        try check(s.motions.count <= 8 && Set(s.motions.map(\.id)).count == s.motions.count, "waves")
        for w in s.motions {
            try check(w.beats.isFinite && (0.25...64).contains(w.beats) && w.hz.isFinite && (0.01...4).contains(w.hz), "wave rate")
            try check(normalized([w.phase,w.slope,w.smoothing]) && w.targets.count <= 4 && Set(w.targets.map(\.id)).count == w.targets.count, "wave settings")
            try check(w.trigger.map { ids.contains($0) } ?? true, "wave trigger")
            for t in w.targets {
                try check(ids.contains(t.trackID) && t.cc < 128 && normalized([t.minimum,t.maximum,t.depth]), "wave destination")
            }
        }
        try check(s.turnEvents.count <= 32 && Set(s.turnEvents.map(\.id)).count == s.turnEvents.count, "turn events")
        for e in s.turnEvents {
            try check((1...128).contains(e.every) && (0...127).contains(e.offset) && normalized([e.amount,e.probability]), "turn event")
            try check([4,6,8,10,12,20].contains(e.diceSides) && e.dieScales.count == 20, "turn die")
            try check(e.target.map { ids.contains($0) } ?? true, "turn target")
        }
        if let a=s.algorhythm { try a.validate(trackIDs:ids) }
        let modules = s.modules ?? []
        try check(modules.count <= 16 && Set(modules.map(\.id)).count == modules.count, "module identities")
        let moduleOutputs = modules.flatMap(\.outputs)
        try check(Set(moduleOutputs.map(\.id)).count == moduleOutputs.count, "module output identities")
        for module in modules {
            try check(module.outputs.count <= 16, "module outputs")
            try check(module.lanes.count == (module.kind == .rhythm ? 3 : 0), "module rhythm lanes")
            for lane in module.lanes {
                try check((2...32).contains(lane.ring.steps) && (0...lane.ring.steps).contains(lane.ring.hits)
                    && (0..<lane.ring.steps).contains(lane.ring.rotation) && (24...96).contains(lane.note)
                    && lane.overrides.keys.allSatisfy { (0..<lane.ring.steps).contains($0) }, "module rhythm")
            }
            let rates: [Double] = module.kind == .rhythm ? [0.25, 0.5, 1] : module.kind.harmonic ? [1, 2, 4, 8, 16] : [0.25]
            try check(rates.contains(module.pace)
                && (-12...12).contains(module.register) && (1...4).contains(module.voiceCount)
                && (0.05...0.95).contains(module.articulation) && normalized([module.variation])
                && DanceStyle.allCases.indices.contains(module.style), "module controls")
            try check(module.degrees.count == 4 && module.degrees.allSatisfy { (0...6).contains($0) }
                && module.inversions.count == 4 && module.inversions.allSatisfy { (0...3).contains($0) }
                && module.chordLocks.allSatisfy { module.degrees.indices.contains($0) }, "module progression")
            for output in module.outputs {
                try check((1...16).contains(output.channel) && (0...4).contains(output.voice) && (0..<max(1, module.lanes.count)).contains(output.lane), "module route")
            }
        }
        let d=s.decision
        try check(normalized([d.headsProbability]) && [4,6,8,10,12,20].contains(d.sides), "coin/die")
        try check(d.faces.count == 20 && !d.faces.contains(.die) && d.degrees.count == 20 && d.degrees.allSatisfy { (0...127).contains($0) }, "die mappings")
        let h=s.harmony
        try check(h.movement.map { normalized([$0]) } ?? true, "harmonic movement")
        try check((1...32).contains(h.steps.count) && (0..<h.steps.count).contains(h.cursor), "progression")
        try check((-12...12).contains(h.transpose) && h.anchor.isFinite && (0...1e12).contains(h.anchor), "harmony position")
        try check(Set(h.steps.map(\.id)).count == h.steps.count, "chord identities")
        for step in h.steps {
            try check((1...64).contains(step.duration) && (0...3).contains(step.inversion), "chord duration/inversion")
        }
        _ = try h.plan(key: s.root, scale: s.scale)
    }

    static func decode(_ data: Data) throws -> SessionDocument {
        guard data.count <= 2_000_000 else { throw HarmonyError.file("Session exceeds the 2 MB limit.") }
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate()
        return result
    }
}

extension Session {
    func document() throws -> SessionDocument {
        var savedTracks = tracks
        let bindings = tracks.compactMap { track -> SessionDocument.Binding? in
            guard !track.usesPreview, let uid = outputs.first(where: { $0.id == track.destination })?.uniqueID else { return nil }
            return SessionDocument.Binding(trackID: track.id, uniqueID: uid)
        }
        for index in savedTracks.indices {
            savedTracks[index].vibeValues = [:]
            if !savedTracks[index].usesPreview { savedTracks[index].destination = 0 }
        }
        var savedModules = modules
        for i in savedModules.indices {
            for j in savedModules[i].outputs.indices where !savedModules[i].outputs[j].software {
                savedModules[i].outputs[j].endpoint = 0
            }
        }
        var h = harmony
        h.cursor = min(h.cursor,max(0,h.steps.count - 1)); h.anchor = 0
        let snapshot = Snapshot(tracks: savedTracks, bpm: bpm, root: root, scale: scale, seed: seed, chaos: chaos,
            motions: motions, diceSides: diceSides, rollScope: rollScope, rollSource: rollSource, rollOnHit: rollOnHit,
            masterTrack: masterTrack, turnEvents: turnEvents, harmony: h, decision: decision, algorhythm: algorhythm, modules: savedModules)
        let document = SessionDocument(snapshot: snapshot, hardwareBindings: bindings)
        try document.validate()
        return document
    }

    func loadDocument(_ document: SessionDocument, outputs available: [Destination]) throws {
        try document.validate()
        if running { stop() }
        guard !fault else { throw HarmonyError.file("Resolve MIDI cleanup with Panic before loading a session.") }
        var loaded = document.snapshot.tracks
        var missing = 0
        for index in loaded.indices where !loaded[index].usesPreview {
            let saved = document.hardwareBindings.first { $0.trackID == loaded[index].id }
            let matches = saved.map { binding in available.filter { $0.uniqueID == binding.uniqueID } } ?? []
            if matches.count == 1 { loaded[index].destination = matches[0].id }
            else { loaded[index].destination = 0; loaded[index].enabled = false; missing += 1 }
        }
        for index in loaded.indices { loaded[index].vibeValues = [:] }
        let s=document.snapshot
        capture = Snapshot(tracks: loaded, bpm: s.bpm, root: s.root, scale: s.scale, seed: s.seed, chaos: s.chaos,
            motions: s.motions, diceSides: s.diceSides, rollScope: s.rollScope, rollSource: s.rollSource,
            rollOnHit: s.rollOnHit, masterTrack: s.masterTrack, turnEvents: s.turnEvents, harmony: s.harmony, decision: s.decision, algorhythm: s.algorhythm, modules: s.modules)
        restore()
        outputs = available
        let disconnected = modules.flatMap(\.outputs).filter { !$0.software && $0.hardwareEndpoint(in: available) == nil }.count
        if disconnected > 0 { message = "Session loaded. Review \(disconnected) module MIDI output(s)."; return }
        message = missing == 0 ? "Session loaded. Press Play when ready." : "Session loaded; \(missing) hardware track(s) need output selection."
    }

    func saveSessionFile() {
        do {
            let document = try document()
            let panel=NSSavePanel(); panel.allowedContentTypes = [.json]; panel.nameFieldStringValue="SYNTHPLAYR-session.json"
            guard panel.runModal() == .OK, let url=panel.url else { return }
            let encoder=JSONEncoder(); encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
            try encoder.encode(document).write(to: url, options: .atomic)
            message="Session saved to \(url.lastPathComponent)."
        } catch { message=error.localizedDescription }
    }

    func openSessionFile() {
        let panel=NSOpenPanel(); panel.allowedContentTypes=[.json]; panel.allowsMultipleSelection=false
        guard panel.runModal() == .OK, let url=panel.url else { return }
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 2_000_000 else { throw HarmonyError.file("Session exceeds the 2 MB limit.") }
            try loadDocument(SessionDocument.decode(Data(contentsOf: url)), outputs: midi.destinations())
        }
        catch { message=error.localizedDescription }
    }
}
