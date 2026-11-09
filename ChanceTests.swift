import Foundation

enum ChanceChecks {
    static func run() throws {
        for demo in HarmonyDemo.allCases {
            let session=Session(); session.algorhythm.enabled=true; session.addDemo(demo)
            precondition(session.tracks.count == 4 && !session.algorhythm.enabled)
            precondition(session.tracks.suffix(3).allSatisfy { $0.enabled && $0.usesPreview })
            let loaded=try SessionDocument.decode(JSONEncoder().encode(session.document()))
            precondition(loaded.snapshot.tracks.suffix(3).map { $0.dance } == session.tracks.suffix(3).map { $0.dance })
        }
        let full=Session()
        for _ in 0..<14 { full.addTrack() }
        let ids=full.tracks.map(\.id); full.addDemo(.aquatic)
        precondition(full.tracks.map(\.id) == ids)
        var chance=ChanceConfig();chance.enabled=true;chance.headsProbability=1;chance.heads = .up
        var rng=PhraseRandom(state:123)
        for _ in 0..<20 { precondition(chance.decide(random:&rng).action == .up) }
        chance.headsProbability=0;chance.tails = .rest
        for _ in 0..<20 { precondition(chance.decide(random:&rng).action == .rest) }
        chance.coin=false;chance.faces=Array(repeating:.degree,count:20);chance.sides=20
        func series() -> [Int] { var r=PhraseRandom(state:765);return (0..<100).map { _ in chance.decide(random:&r).degree } }
        precondition(series()==series() && Set(series()).count > 15)
        let route=Route(endpoint:888,channel:0)
        var events:[[UInt8]]=[]
        let engine=Engine { _,bytes in events.append(bytes);return true }
        var voice=Voice(route:route,profile:.matriarch,notes:[60,62,64],density:1,gate:0.5,interval:1,next:0)
        voice.queuedDecision=NoteDecision(action:.motif)
        chance.coin=true;chance.headsProbability=1;chance.heads = .sustain
        engine.installChance(chance,routes:[route])
        precondition(engine.start([voice]))
        precondition(engine.tick(0));precondition(engine.tick(0.7));precondition(engine.tick(1))
        precondition(events.filter { $0[0] == 0x90 }.count==1 && events.filter { $0[0] == 0x80 }.isEmpty)
        engine.configure(route,density:1,gate:0.5,noise:NoiseSettings(),chaos:0,muted:true)
        precondition(engine.tick(1.1));precondition(events.filter { $0[0] == 0x80 }.count==1)
        precondition(engine.stop(panic:true))
        events=[];chance.heads = .rest;voice.queuedDecision=nil
        engine.installChance(chance,routes:[route]);precondition(engine.start([voice]))
        precondition(engine.tick(0));precondition(events.isEmpty);precondition(engine.stop())
        let s=Session();s.addHarmonyDemo();s.decision=chance;s.tracks[1].useChance=true
        let encoded=try JSONEncoder().encode(s.document())
        let restored=try SessionDocument.decode(encoded)
        precondition(restored.snapshot.decision.heads == .rest && restored.snapshot.tracks[1].useChance)
        precondition(s.tracks.suffix(3).allSatisfy { $0.profile == .software })
        precondition(s.tracks.suffix(3).map(\.harmonyRole)==[.chords,.roots,.arpeggio])
        print("PASS: deterministic coin/dice mappings, real sustain versus retrigger, rest, immediate mute, chance persistence and harmony demo")
    }
}
