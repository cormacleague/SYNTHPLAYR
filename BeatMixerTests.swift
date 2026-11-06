import Foundation

enum BeatMixerChecks {
    static func run() throws {
        var t=Track(.software,density:0.75,division:2,previewChannel:0)
        t.destination=PreviewSynth.endpoint;t.enabled=true;t.internalSettings.sound = .hat
        var b=BeatSettings();b.enabled=true;b.preset = .trap
        let part=b.part(t)!
        precondition(part.mask!.count==48 && part.intervalBeats==1.0/12)
        var onsets:[Double]=[], now=0.0
        let route=Route(endpoint:123,channel:0)
        let engine=Engine { _,bytes in if bytes[0]==0x90 && bytes[2]>0 {onsets.append(now)};return true }
        precondition(engine.start([Voice(route:route,profile:.software,notes:[60],density:1,gate:0.5,interval:0.5/12,next:0)]))
        engine.resetClock(bpm:120,turnLength:4,at:0)
        engine.expression(route,mask:part.mask,beats:part.intervalBeats)
        for ms in 0..<4000 {now=Double(ms)/1000;precondition(engine.tick(now))}
        let expected=(0..<2).flatMap {bar in BeatPreset.trap.hits(.hats).map {Double(bar)*2+Double($0)/24} }
        precondition(onsets.count==expected.count)
        for (actual,wanted) in zip(onsets,expected) {precondition(abs(actual-wanted)<0.002)}
        precondition(engine.stop(panic:true))
        precondition(BeatPreset.son32.hits(.snare)==[0,6,12,20,24])
        precondition(Set(BeatPreset.son23.hits(.snare))==Set(BeatPreset.son32.hits(.snare).map {($0+16)%32}))
        for preset in BeatPreset.allCases {for role in [BeatRole.kick,.snare,.hats,.bass] {
            let hits=preset.hits(role);precondition(Set(hits).count==hits.count && hits.allSatisfy {(0..<(preset.ticks*4*preset.bars)).contains($0)})
        }}
        t.locked=true;precondition(b.part(t)==nil);t.locked=false
        let session=Session();session.algorhythm.beatSettings=b;session.tracks=[t]
        precondition(!session.algorhythm.enabled && session.rhythmPart(t) != nil)
        session.algorhythm.enabled=true;session.updateComposition(at:0)
        precondition(session.rhythmPart(t)?.intervalBeats==1.0/12)
        session.tracks[0].mix.flange=0.5;session.tracks[0].mix.granular=0.7
        session.algorhythm.effects.masterVolume=0.4
        let encoded=try JSONEncoder().encode(session.document())
        let decoded=try SessionDocument.decode(encoded)
        precondition(decoded.snapshot.tracks[0].mix.granular==0.7 && decoded.snapshot.algorhythm?.beatSettings.preset == .trap)
        var old=try JSONSerialization.jsonObject(with:encoded) as! [String:Any]
        var snap=old["snapshot"] as! [String:Any];var tracks=snap["tracks"] as! [[String:Any]]
        tracks[0].removeValue(forKey:"mixer");snap["tracks"]=tracks
        var algo=snap["algorhythm"] as! [String:Any];algo.removeValue(forKey:"beat")
        var fx=algo["effects"] as! [String:Any];fx.removeValue(forKey:"masterVolume");algo["effects"]=fx
        snap["algorhythm"]=algo;old["snapshot"]=snap
        let legacy=try SessionDocument.decode(JSONSerialization.data(withJSONObject:old))
        precondition(legacy.snapshot.tracks[0].mix==TrackMix() && legacy.snapshot.algorhythm?.beatSettings.enabled==false)
        session.tracks[0].mix.grainPitch = .nan
        do {try session.document().validate();preconditionFailure("NaN mixer accepted")} catch {}

        let core=PreviewCore(sampleRate:8000)
        core.configure(channel:0,profile:.software,notes:[60],root:0,scale:.major)
        var mix=TrackMix();mix.pan=0;core.setMix(channel:0,mix:mix)
        core.receive([0x90,60,100])
        var left=[Float](repeating:0,count:2048),right=left
        left.withUnsafeMutableBufferPointer {l in right.withUnsafeMutableBufferPointer {r in core.render(l.baseAddress!,frames:l.count,right:r.baseAddress!)}}
        precondition(left.contains {abs($0)>0.001} && right.allSatisfy {abs($0)<0.00001})
        mix.pan=1;core.setMix(channel:0,mix:mix)
        left.withUnsafeMutableBufferPointer {l in right.withUnsafeMutableBufferPointer {r in core.render(l.baseAddress!,frames:l.count,right:r.baseAddress!)}}
        precondition(right.contains {abs($0)>0.001} && left.allSatisfy {abs($0)<0.00001})
        var master=AtmosphereEffects();master.masterVolume=0;core.setEffects(master)
        left.withUnsafeMutableBufferPointer {core.render($0.baseAddress!,frames:$0.count)}
        left.withUnsafeMutableBufferPointer {core.render($0.baseAddress!,frames:$0.count)}
        precondition(left.suffix(100).allSatisfy {abs($0)<0.001})
        let dsp=TrackMixDSP(rate:8000)
        mix=TrackMix();mix.flange=1;mix.crush=1;mix.bits=0.2;mix.reduction=0.5
        mix.granular=1;mix.grainDensity=1;mix.grainSpread=1;mix.reverb=0.5;mix.delay=0.5
        var energy=0.0
        for i in 0..<24000 {let sample=dsp.sample(sin(Double(i)*0.1)*0.2,mix:mix);precondition(sample.isFinite && abs(sample)<2);energy+=abs(sample)}
        precondition(energy>1)
        mix.freeze=true
        var frozenEnergy=0.0
        for _ in 0..<4000 {frozenEnergy+=abs(dsp.sample(0,mix:mix))}
        precondition(frozenEnergy>1)
        dsp.clear()
        for _ in 0..<4000 {precondition(abs(dsp.sample(0,mix:mix))<0.00001)}
        // Removed/reused internal slots must not retain frozen audio.
        core.resetMix(channel:0)
        core.receive([0xB0,120,0]);master.masterVolume=1;core.setEffects(master)
        left.withUnsafeMutableBufferPointer {core.render($0.baseAddress!,frames:$0.count)}
        precondition(left.suffix(100).allSatisfy {abs($0)<0.00001})
        var modulated=TrackMix();modulated.modulate(.granular,value:0.6)
        precondition(modulated.granular==0.6 && TurnAction.grainPitch.mixTarget == .grainPitch)
        print("PASS: Beat/Blur independence, two-bar clave, exact triplet onsets, stereo mix, master gain, FX/grain freeze and clear, migration and validation")
    }
}
