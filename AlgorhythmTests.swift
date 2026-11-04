import Foundation

enum AlgorhythmChecks {
    static func run() throws {
        let config=AlgorhythmSettings()
        try config.validate(trackIDs:[])
        var a=AlgorhythmRuntime(),b=AlgorhythmRuntime()
        a.reset(seed:42,weather:config.weather);b.reset(seed:42,weather:config.weather)
        for phrase in 0..<100 {
            a.phrase=phrase;b.phrase=phrase
            precondition(a.choose(config)==b.choose(config))
            precondition(a.streak <= config.maximumStreak)
        }
        a.reset(seed:42,weather:config.weather);b.reset(seed:42,weather:config.weather)
        for i in 0..<100 {
            a.seconds=Double(i);_ = a.weather(config)
            a.phrase=i;b.phrase=i
            precondition(a.choose(config)==b.choose(config),"Modulation must not consume the musical chance stream")
        }
        var wheel=config;wheel.coin=false
        wheel.wheel=[ChanceSegment(action:.chord,weight:10,minimumTension:1),ChanceSegment(action:.thin,weight:1)]
        a.currentWeather.tension=0;a.lastSegment=nil
        precondition(a.probabilities(wheel)==[0,1] && a.choose(wheel,forced:true) == .thin)
        wheel.wheel[1].weight=0
        precondition(a.choose(wheel,forced:true) == .stay)
        var dice=config;dice.useDice=true;dice.diceCount=2;dice.diceSides=6;dice.faceWeights=Array(repeating:0,count:20);dice.faceWeights[5]=1
        dice.diceActions[12] = .home
        precondition(a.choose(dice,forced:true) == .home)
        dice.diceCombine = .highest;dice.diceActions[6] = .brighten
        precondition(a.choose(dice,forced:true) == .brighten)

        for scale in Scale.allCases {
            if let h=AlgorhythmRuntime.progression(key:4,scale:scale,theory:.tonal,tension:0.5,seed:123) {
                let allowed=Set(scale.degrees.map { pitchClass(4+$0) })
                for chord in try h.plan(key:4,scale:scale).chords { precondition(Set(chord.pitchClasses).isSubset(of:allowed)) }
            }
        }
        let m=AlgorhythmRuntime.motif(seed:44,previous:Array(repeating:3,count:8),memory:0,tension:0.5)
        precondition(m.count==8 && m.allSatisfy { (0...7).contains($0) } && m.last==0)
        precondition(m==AlgorhythmRuntime.motif(seed:44,previous:Array(repeating:3,count:8),memory:0,tension:0.5))
        precondition(AlgorhythmRuntime.mask(role:.kick,style:.groove,density:0.5,index:0)==AlgorhythmRuntime.mask(role:.bass,style:.groove,density:0.5,index:1))
        a.reset(seed:1,weather:config.weather);a.advanceTime(wall:0,paused:false);a.advanceTime(wall:1,paused:false)
        a.advanceTime(wall:20,paused:true);precondition(a.seconds==1)
        a.advanceTime(wall:1000,paused:false);precondition(a.seconds==2)
        for source in DriftSource.allCases {
            var c=config;c.source=source;c.depth=1
            for i in 0..<300 { a.seconds=Double(i)*5;precondition(a.weather(c).values.allSatisfy { $0.isFinite && (0...1).contains($0) }) }
        }
        var color=config;color.paletteRGB=[1,0,0]
        precondition(color.colorSeed==color.colorSeed && color.colorWeather.warmth==1)
        color.paletteRGB=[0,0,1];precondition(color.colorWeather.warmth==0)

        // Shared swing remains on its grid: no duplicate odd steps or accumulated drift.
        var events:[Double]=[];var time=0.0
        let route=Route(endpoint:999,channel:0)
        let engine=Engine { _,bytes in if bytes[0]==0x90 && bytes[2]>0 { events.append(time) };return true }
        precondition(engine.start([Voice(route:route,profile:.sirin,notes:[60],density:1,gate:0.5,interval:0.125,next:0)]))
        engine.resetClock(bpm:120,turnLength:4,at:0)
        engine.expression(route,mask:Array(repeating:true,count:16),beats:0.25,swing:1)
        for ms in 0..<2000 { time=Double(ms)/1000;precondition(engine.tick(time)) }
        precondition(events.count==16)
        for (i,event) in events.enumerated() {
            let expected=Double(i)*0.125+(i%2 == 1 ? 0.125*0.35 : 0)
            precondition(abs(event-expected)<0.002,"Shared groove drifted")
        }
        precondition(engine.stop(panic:true))

        let session=Session();session.algorhythm.enabled=true
        session.tracks[0].enabled=true;session.tracks[0].destination=999
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let original=try encoder.encode(session.tracks)
        session.ensemble.reset(seed:42,weather:session.algorhythm.weather)
        session.updateComposition(at:0)
        precondition(session.ensemble.parts.count==1 && session.activeHarmony.enabled)
        session.tracks[0].locked=true
        precondition(session.composed(session.tracks[0]).density==session.tracks[0].density)
        session.tracks[0].locked=false
        let unchanged=try encoder.encode(session.tracks)
        precondition(unchanged==original)
        session.algorhythm.paused=true;session.updateComposition(at:10)
        let seconds=session.ensemble.seconds
        session.updateComposition(at:100);precondition(session.ensemble.seconds==seconds)
        session.save();session.algorhythm.weather.blur=0;session.restore()
        precondition(session.algorhythm.weather.blur==config.weather.blur)
        let encoded=try JSONEncoder().encode(session.document())
        let document=try SessionDocument.decode(encoded)
        precondition(document.snapshot.algorhythm?.paused==true)
        var json=try JSONSerialization.jsonObject(with:encoded) as! [String:Any]
        var snapshot=json["snapshot"] as! [String:Any];snapshot.removeValue(forKey:"algorhythm");json["snapshot"]=snapshot
        let old=try SessionDocument.decode(JSONSerialization.data(withJSONObject:json))
        precondition(old.snapshot.algorhythm==nil)
        var broken=document;broken.snapshot.algorhythm?.diceActions=[]
        do { try broken.validate();preconditionFailure("Accepted broken dice mappings") } catch { }

        // Impulse response is finite, has a tail, and clears without stale echoes.
        let dsp=AtmosphereDSP(sampleRate:1000)
        var effects=AtmosphereEffects();effects.enabled=true;effects.delaySeconds=0.1;effects.delay=1;effects.reverb=1;effects.feedback=1
        var energy=0.0
        for i in 0..<3000 {
            let value=dsp.sample(i==0 ? 1 : 0,settings:effects,fade:1)
            precondition(value.isFinite && abs(value)<=1)
            if i>20 { energy += abs(value) }
        }
        precondition(energy>0.01)
        dsp.clear()
        for _ in 0..<100 { precondition(abs(dsp.sample(0,settings:effects,fade:1))<0.000001) }
        print("PASS: ensemble rules, constrained harmony, weighted chance, seed color, bounded drift, pause, shared swing, old-session migration and effect-tail cleanup")
    }
}
