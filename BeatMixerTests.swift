import Foundation

enum BeatMixerChecks {
    static func run() throws {
        let kitSession = Session()
        // Repeat deletion/replacement, including a partial kit at the 16-track limit.
        for _ in 0..<4 {
            kitSession.addDrumKit()
            precondition(kitSession.tracks.count == 4)
            for id in kitSession.tracks.filter({$0.usesPreview}).map(\.id) { kitSession.removeTrack(id) }
            precondition(kitSession.canAddDrumKit && kitSession.tracks.count == 1)
        }
        kitSession.addDrumKit()
        while kitSession.tracks.count < 16 { kitSession.addTrack() }
        precondition(!kitSession.canAddDrumKit)
        let snare = kitSession.tracks.first {$0.internalSettings.sound == .snare}!
        kitSession.removeTrack(snare.id)
        precondition(kitSession.canAddDrumKit && kitSession.drumKitSounds == [.snare])
        kitSession.addDrumKit()
        precondition(kitSession.tracks.count == 16 && Set(kitSession.tracks.map(\.previewChannel)).count == 16)
        kitSession.addDrumKit();precondition(kitSession.tracks.count == 16)
        let creative = Session();creative.addInternal(.pad);creative.addInternal(.keys)
        creative.tracks[0].locked = true
        creative.addAutodice()
        precondition(creative.turnEvents.count == 2 && creative.turnEvents.allSatisfy {$0.action == .musicalDice && $0.target != creative.tracks[0].id})
        let key = creative.root, scale = creative.scale, pattern = creative.tracks[1].ring
        for face in 0..<20 {creative.applyMusicalDie(creative.turnEvents[0],face:face)}
        precondition(creative.root == key && creative.scale == scale && creative.tracks[1].ring.steps == pattern.steps)
        creative.tracks[1].noise.frozen = true
        let motif = creative.tracks[1].noise.motif
        creative.applyMusicalDie(creative.turnEvents[0],face:1)
        precondition(creative.tracks[1].noise.motif == motif)
        creative.addBlurWaves()
        precondition(creative.motions.count == 2 && creative.motions.allSatisfy {$0.followsBlur == true && $0.targets.count == 1})
        creative.algorhythm.enabled = true
        creative.updateComposition(at:0)
        let originalMix = creative.tracks[2].mix
        precondition(creative.blurMix(creative.tracks[2]).reverb > originalMix.reverb)
        creative.algorhythm.blurEffectsAmount = 0
        precondition(creative.blurMix(creative.tracks[2]) == originalMix)
        creative.algorhythm.blurEffectsAmount = 0.5
        precondition(creative.blurMix(creative.tracks[1]) == creative.tracks[1].mix)
        precondition(creative.blurWaveValue(1,wave:creative.motions[0]) < 1)
        let restored = try SessionDocument.decode(JSONEncoder().encode(creative.document()))
        precondition(restored.snapshot.motions[0].followsBlur == true && restored.snapshot.turnEvents[0].action == .musicalDice)
        creative.algorhythm.blurEffectsAmount = .nan
        do {try creative.document().validate();preconditionFailure("NaN Blur accepted")} catch {}
        print("PASS: repeated/partial drum kit replacement, slot reuse, Autodice protections, Blur boundaries and persistence")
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
