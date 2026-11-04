import Foundation

enum HarmonyChecks {
    static func run() throws {
        func chord(_ s:String, _ root:Int=4, _ scale:Scale = .minor) throws -> Chord { try Chord.parse(s,key:root,scale:scale) }
        do { let valid = try chord("Em7").pitchClasses == [4,7,11,2]; precondition(valid) }
        do { let valid = try chord("Cmaj7").pitchClasses == [0,4,7,11]; precondition(valid) }
        do { let valid = try chord("Bdim7").pitchClasses == [11,2,5,8]; precondition(valid) }
        do { let valid = try chord("F#m7b5").pitchClasses == [6,9,0,4]; precondition(valid) }
        do { let valid = try chord("ii7",0,.major).pitchClasses == [2,5,9,0]; precondition(valid) }
        do { let valid = try chord("bVII",0,.minor).root == 10; precondition(valid) }
        do { let valid = try chord("C/E").bass == 4; precondition(valid) }
        do { _ = try chord("Cgarbage"); preconditionFailure("invalid chord accepted") } catch {}
        let e=try chord("Em7")
        let first=Voicing.notes(e,low:48,high:76,count:4,inversion:0,style:.smooth,previous:[])
        precondition(first.count == 4 && Set(first.map { $0 % 12 }) == Set(e.pitchClasses))
        precondition(first == first.sorted() && first[0] % 12 == 4)
        let inverted=Voicing.notes(e,low:48,high:76,count:4,inversion:1,style:.close,previous:[])
        precondition(inverted.first! % 12 == 7)
        var h=HarmonySettings();h.enabled=true;h.unit = .beats;h.steps=[ProgressionStep(symbol:"Em7",duration:2),ProgressionStep(symbol:"Cmaj7",duration:3)]
        precondition(h.index(at:0)==0 && h.index(at:2)==1 && h.index(at:5)==0)
        h.loop=false;precondition(h.index(at:500)==1);h.loop=true
        let plan=try h.plan(key:4,scale:.minor)
        let route=Route(endpoint:123,channel:0)
        var events:[[UInt8]]=[];var failAt:Int?=nil;var ons=0
        let engine=Engine { _,bytes in
            events.append(bytes)
            if bytes[0] == 0x90 && bytes[2] > 0 { ons += 1; return ons != failAt }
            return true
        }
        let voice=Voice(route:route,profile:.matriarch,notes:[60],density:1,gate:0.5,interval:1,next:0)
        precondition(engine.start([voice]))
        engine.resetClock(bpm:60,turnLength:4,at:0)
        engine.installHarmony(plan,configs:[route:HarmonyVoiceConfig(role:.chords,bias:1,low:48,high:76,maximumNotes:20)])
        precondition(engine.tick(0));precondition(events.filter { $0[0]==0x90 }.count==4)
        precondition(engine.tick(0.6));precondition(events.filter { $0[0]==0x80 }.count==4)
        precondition(engine.tick(2));precondition(events.filter { $0[0]==0x90 }.suffix(4).allSatisfy { [0,4,7,11].contains(Int($0[1]) % 12) })
        precondition(engine.stop(panic:true))
        events=[];ons=0;failAt=3
        precondition(engine.start([voice]));engine.resetClock(bpm:60,turnLength:4,at:0)
        precondition(!engine.tick(0));precondition(engine.stop())
        precondition(events.filter { $0[0]==0x80 }.count==3) // Includes uncertain third send.
        events=[];ons=0;failAt=nil
        let bass=Voice(route:route,profile:.sirin,notes:[60],density:1,gate:0.5,interval:1,next:0)
        precondition(engine.start([bass]))
        engine.installHarmony(plan,configs:[route:HarmonyVoiceConfig(role:.chords,bias:1,low:36,high:60,maximumNotes:4)])
        precondition(engine.tick(0));precondition(events.filter { $0[0]==0x90 }.count==1)
        precondition(engine.stop())

        let s=Session();s.addInternal(.keys);s.harmony=h;s.tracks[1].harmonyRole = .chords
        s.turnEvents=[TurnEvent(action:.rollDice,diceSides:20)]
        let document=try s.document()
        let decoded=try SessionDocument.decode(JSONEncoder().encode(document))
        precondition(decoded.snapshot.tracks.map(\.id)==s.tracks.map(\.id))
        precondition(decoded.snapshot.harmony.steps.map(\.symbol)==h.steps.map(\.symbol))
        precondition(decoded.snapshot.turnEvents[0].diceSides==20)
        let loaded=Session();try loaded.loadDocument(decoded,outputs:[])
        precondition(!loaded.running && loaded.tracks[1].harmonyRole == .chords)
        precondition(loaded.tracks[0].destination == 0 && !loaded.tracks[0].enabled)
        let bad=try JSONSerialization.jsonObject(with: JSONEncoder().encode(document)) as! [String:Any]
        var invalid=bad; var snap=invalid["snapshot"] as! [String:Any];snap["bpm"]=0;invalid["snapshot"]=snap
        do { _ = try SessionDocument.decode(JSONSerialization.data(withJSONObject:invalid));preconditionFailure("invalid tempo accepted") } catch {}
        print("PASS: chord parsing, Roman numerals, inversions, bounded voicings, harmonic scheduling, partial-chord cleanup, Sirin mono limit and session round-trip/validation")
    }
}
