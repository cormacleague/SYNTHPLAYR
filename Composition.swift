import Foundation

extension Session {
    var activeHarmony: HarmonySettings { algorhythm.enabled ? (ensemble.harmony ?? HarmonySettings(enabled:false)) : harmony }
    var effectiveTracks: [Track] { tracks.map { beatAdjusted(composed($0)) } }
    func composed(_ original: Track) -> Track {
        guard algorhythm.enabled, !original.locked, !original.noise.frozen,
              let part=ensemble.parts[original.id], part.role != .manual else { return original }
        var t=original
        var w=ensemble.currentWeather
        let independent=sin(ensemble.seconds/max(1,algorhythm.periodMinutes*60)*2*Double.pi + Double(t.previewChannel)*1.73)
        let local=independent*algorhythm.depth*(1-algorhythm.correlation)
        if algorhythm.evolve {
            if algorhythm.evolveDensity { w.density=unit(w.density+local) }
            if algorhythm.evolveTone { w.warmth=unit(w.warmth-local) }
        }
        t.euclidean=false
        t.noise.motif=part.motif
        t.noise.kind = .markov
        t.noise.pitch=(1-w.memory)*0.6
        t.noise.spread=0.1+w.tension*0.4
        t.noise.outside=algorhythm.theory == .free ? original.noise.outside : 0
        t.noise.rhythm=0.4
        t.noise.velocity=0.12
        t.density=unit((0.2+w.density*0.8)*(1-w.space*0.65))
        t.gate=min(0.95,0.45+w.blur*0.5)
        t.chordBias=1-w.tension*0.35
        switch part.role {
        case .drone: t.harmonyRole = .chords;t.density=1;t.gate=0.95
        case .bloom:t.harmonyRole = .chords;t.density=0.7;t.gate=0.9
        case .bass:t.harmonyRole = .roots;t.density=max(0.55,t.density)
        case .cloud:t.harmonyRole = .tones;t.noise.kind = .bell;t.noise.spread=0.2+w.blur*0.5
        case .drift:t.harmonyRole = .tones;t.noise.kind = .walk
        case .visitor:
            t.harmonyRole = .arpeggio
            if (ensemble.phrase+Int(t.previewChannel))%3 != 0 { t.density=0 }
        case .kick,.snare,.hats:t.harmonyRole = .independent;t.density=max(0.5,t.density)
        case .dust:t.harmonyRole = .independent;t.density*=0.6
        default: break
        }
        if algorhythm.theory == .scale || algorhythm.theory == .free { t.harmonyRole = .independent }
        // Phase8 remains a resonator-slot instrument, never retuned by harmony.
        if t.profile == .phase8 || t.internalSettings.sound.percussion { t.harmonyRole = .independent }
        if t.profile == .sirin && !t.usesPreview && t.harmonyRole == .chords { t.harmonyRole = .roots }
        t.internalSettings.tone=unit(0.75-w.warmth*0.65)
        if !t.internalSettings.sound.percussion {
            t.internalSettings.attack=max(original.internalSettings.attack,w.blur*0.75)
            t.internalSettings.release=max(original.internalSettings.release,w.blur)
        }
        let breath=part.role == .bloom ? 0.2+0.8*pow((1-cos(ensemble.seconds*2*Double.pi/32))/2,2) : 1
        t.internalSettings.level=original.internalSettings.level*(0.55+w.density*0.35)*breath
        return t
    }
    func updateComposition(at wall: Double) {
        guard algorhythm.enabled else {
            preview.setEffects(algorhythm.effects)
            return
        }
        ensemble.advanceTime(wall:wall,paused:algorhythm.paused)
        let old = ensemble.lastConfig
        let structuralChange = old == nil || old?.style != algorhythm.style || old?.theory != algorhythm.theory
            || old?.roles != algorhythm.roles || old?.phraseBars != algorhythm.phraseBars
            || ensemble.lastKey != root || ensemble.lastScale != scale
        if old?.weather != algorhythm.weather { ensemble.actionWeather=algorhythm.weather }
        ensemble.lastConfig=algorhythm;ensemble.lastKey=root;ensemble.lastScale=scale
        if structuralChange { ensemble.phrase = -1 }
        if !algorhythm.paused {
            ensemble.currentWeather=ensemble.weather(algorhythm)
            let phrase=Int(engine.musicalTime.beats/Double(algorhythm.phraseBars*4))
            let pending=ensemble.pendingAction;ensemble.pendingAction=nil
            let newPhrase=phrase != ensemble.phrase
            if newPhrase || pending != nil {
                let initial=ensemble.phrase < 0
                ensemble.phrase=phrase
                let action=pending ?? (initial ? .stay : ensemble.choose(algorhythm))
                ensemble.act(action,config:algorhythm)
                if action == .home { ensemble.parts.removeAll() }
                if ensemble.harmony == nil || action == .chord || action == .home || initial {
                    var h=AlgorhythmRuntime.progression(key:root,scale:scale,theory:algorhythm.theory,tension:ensemble.currentWeather.tension,
                        seed:UInt64(clamping:seed) &+ UInt64(ensemble.generation))
                    h?.anchor=engine.musicalTime.beats
                    ensemble.harmony=h
                }
                for (index,t) in tracks.enumerated() {
                    let role=AlgorhythmRuntime.role(t,config:algorhythm,index:index)
                    let old=ensemble.parts[t.id]?.motif ?? t.noise.motif
                    let motif=AlgorhythmRuntime.motif(seed:UInt64(clamping:seed) &+ UInt64(t.previewChannel)*101 &+ UInt64(ensemble.generation),
                        previous:old,memory:ensemble.currentWeather.memory,tension:ensemble.currentWeather.tension)
                    let ambient=algorhythm.style == .ambient || algorhythm.style == .soundArt
                    let beat:Double = role == .drone ? 8 : role == .bloom ? 4 : ambient && ![.kick,.snare,.hats,.bass].contains(role) ? (ensemble.currentWeather.motion < 0.3 ? 2 : 1) : 0.25
                    let mask:[Bool] = [.drone,.bloom].contains(role) ? [true] : AlgorhythmRuntime.mask(role:role,style:algorhythm.style,density:ensemble.currentWeather.density,index:index)
                    ensemble.parts[t.id]=EnsemblePart(role:role,mask:mask,intervalBeats:beat,motif:motif)
                }
                ensemble.parts=ensemble.parts.filter { id,_ in tracks.contains { $0.id == id } }
            }
        }
        // Admission of tracks added between phrase boundaries doesn't restart the ensemble.
        for (i,t) in tracks.enumerated() where ensemble.parts[t.id] == nil {
            let role=AlgorhythmRuntime.role(t,config:algorhythm,index:i)
            ensemble.parts[t.id]=EnsemblePart(role:role,mask:AlgorhythmRuntime.mask(role:role,style:algorhythm.style,density:ensemble.currentWeather.density,index:i),motif:t.noise.motif)
        }
        var fade=1.0
        if algorhythm.fadeMinutes > 0 {
            fade=unit(1-(ensemble.seconds-algorhythm.fadeMinutes*60)/algorhythm.fadeDuration)
            if fade <= 0 && running { stop();message="Ambient session faded out.";return }
        }
        var effects=algorhythm.effects
        if effects.enabled { effects.reverb=unit(effects.reverb+ensemble.currentWeather.blur*0.2) }
        preview.setEffects(effects,fade:fade)
        display.ensembleResult=ensemble.result
        display.ensembleWeather=ensemble.currentWeather
        display.ensembleScene=algorhythm.scenesEnabled ? algorhythm.scenes[min(ensemble.selectedScene,algorhythm.scenes.count-1)].name : "Home"
        display.ensembleSeconds=ensemble.seconds
    }
    func chanceEnsemble() {
        let action=ensemble.choose(algorhythm,forced:true)
        ensemble.pendingAction=action
        display.ensembleResult=ensemble.result
        if !running { ensemble.act(action,config:algorhythm);ensemble.pendingAction=nil }
    }
    func returnEnsembleHome() {
        ensemble.result="Returning to home settings"
        ensemble.pendingAction = .home
        ensemble.previousWeather=ensemble.currentWeather
        ensemble.actionWeather=algorhythm.weather
        ensemble.selectedScene=0;ensemble.sceneStart=ensemble.seconds
        if !running { ensemble.currentWeather=algorhythm.weather }
    }
    func ambientPreset(_ reading: Bool) {
        guard !fault else { return }
        if tracks.count > Self.maximumTracks-3 { message="Make room for three ambient tracks.";return }
        var settings=AlgorhythmSettings();settings.enabled=true;settings.effects.enabled=true
        settings.style=reading ? .ambient : .groove
        if !reading { settings.weather=Weather(space:0.25,warmth:0.55,motion:0.6,tension:0.3,memory:0.7,density:0.7,blur:0.2) }
        algorhythm=settings
        addInternal(.pad);let pad=tracks.count-1
        tracks[pad].low=48;tracks[pad].high=76;tracks[pad].internalSettings.level=0.28
        algorhythm.roles[tracks[pad].id] = .drone
        addInternal(.keys);let melody=tracks.count-1
        tracks[melody].low=60;tracks[melody].high=84;tracks[melody].internalSettings.level=0.22
        algorhythm.roles[tracks[melody].id] = .drift
        addInternal(reading ? .pinkNoise : .bass);let last=tracks.count-1
        tracks[last].internalSettings.level=reading ? 0.1 : 0.3
        algorhythm.roles[tracks[last].id] = reading ? .dust : .bass
        ensemble.reset(seed:seed,weather:algorhythm.weather)
        message=reading ? "Reading scene added. Slow drift, soft voices and internal space effects." : "Ensemble added. Add a drum kit for a shared groove."
    }
}

extension Session {
    func blurMix(_ track: Track) -> TrackMix {
        var mix = track.mix
        guard algorhythm.enabled, track.usesPreview, !track.locked, !track.noise.frozen,
              AlgorhythmRuntime.role(track, config: algorhythm, index: tracks.firstIndex(where: {$0.id == track.id}) ?? 0) != .manual else { return mix }
        let w = ensemble.currentWeather
        let amount = algorhythm.blurEffectsAmount
        let breath = sin(ensemble.seconds / max(8, algorhythm.periodMinutes * 60) * 2 * .pi + Double(track.previewChannel) * 1.73)
        let percussion = track.internalSettings.sound.percussion
        let depth = amount * (percussion ? 0.25 : 1)
        mix.lowpass = unit(mix.lowpass - depth * (w.warmth * 0.2 + w.blur * 0.1))
        mix.pan = unit(mix.pan + breath * depth * w.motion * 0.2)
        mix.reverb = unit(mix.reverb + depth * w.space * w.blur * 0.4)
        mix.delay = unit(mix.delay + depth * w.motion * 0.12)
        mix.flange = unit(mix.flange + depth * w.motion * 0.12)
        if !percussion {
            mix.granular = unit(mix.granular + depth * w.blur * 0.18)
            mix.grainPosition = unit(mix.grainPosition + breath * depth * w.motion * 0.2)
        }
        return mix
    }
    func blurWaveValue(_ value: Double, wave: MotionWave) -> Double {
        guard algorhythm.enabled, wave.followsBlur == true else { return value }
        return unit(0.5 + (value - 0.5) * (0.15 + 0.85 * ensemble.currentWeather.motion))
    }
    func addBlurWaves() {
        guard !fault else { return }
        let eligible = tracks.filter { $0.usesPreview && !$0.locked && !$0.noise.frozen && !$0.internalSettings.sound.percussion }
        guard !eligible.isEmpty else { message = "Add an unlocked internal melodic voice for Blur Waves."; return }
        for kind in [MotionTargetKind.pan, .lowpass] where motions.count < 8 {
            var wave = MotionWave()
            wave.sync = true; wave.beats = kind == .pan ? 64 : 32
            wave.phase = kind == .pan ? 0 : 0.5; wave.smoothing = 0.8
            wave.followsBlur = true; wave.seed = UInt64(clamping: seed) &+ UInt64(motions.count)
            wave.targets = eligible.enumerated().map { i, track in
                MotionTarget(trackID: track.id, kind: kind, minimum: kind == .pan ? 0.3 : 0.65,
                             maximum: kind == .pan ? 0.7 : 0.95, inverted: i % 2 == 1)
            }
            motions.append(wave)
        }
        message = "Added editable Blur Waves. Weather controls their depth while Blur is on."
    }
    func addAutodice() {
        guard !fault else { return }
        let eligible = tracks.filter { !$0.locked && !$0.noise.frozen }
        let count = min(6, min(eligible.count, 32 - turnEvents.count))
        guard count > 0 else { turnMessage = "Make room for events and unlock a voice first."; return }
        for (i, track) in eligible.prefix(count).enumerated() {
            let percussion = track.internalSettings.sound.percussion
            let every = percussion ? 8 : [4,8,16][i % 3]
            turnEvents.append(TurnEvent(every: every, offset: i % 2 == 0 ? 0 : every / 2,
                target: track.id, action: .musicalDice, probability: 0.65, diceSides: [4,6,8][i % 3]))
        }
        turnMessage = "Added \(count) musical dice: phrase-length repeats, 65% chance, key and rhythm anchors preserved."
    }
    func applyMusicalDie(_ event: TurnEvent, face: Int) {
        recordVisualDie(sides: event.diceSides, face: face)
        for i in tracks.indices where !tracks[i].locked && !tracks[i].noise.frozen && (event.target == nil || tracks[i].id == event.target) {
            let percussion = tracks[i].internalSettings.sound.percussion
            switch face % 6 {
            case 1 where !percussion:
                // Scale-degree motion, not chromatic transposition; keep every other motif note.
                for note in tracks[i].noise.motif.indices where note % 2 == 1 {
                    tracks[i].noise.motif[note] = (tracks[i].noise.motif[note] + 1) % 8
                }
                if ensemble.parts[tracks[i].id] != nil { ensemble.parts[tracks[i].id]?.motif = tracks[i].noise.motif }
            case 2 where tracks[i].usesPreview:
                tracks[i].mix.reverb = percussion ? 0.08 : 0.25
            case 3 where tracks[i].usesPreview:
                tracks[i].mix.lowpass = percussion ? 0.95 : 0.8
            case 4 where tracks[i].usesPreview && !percussion:
                tracks[i].mix.grainPosition = 0.3
            case 5 where tracks[i].usesPreview:
                tracks[i].mix.reverb = 0; tracks[i].mix.lowpass = 1
            default: break // Rest/stay faces deliberately leave space.
            }
        }
        rollResult = "Musical d\(event.diceSides): \(face + 1) · " + ["stay","scale-degree variation","space","soften","grain position","clear space"][face % 6]
    }
}

enum HarmonyDemo: String, CaseIterable {
    case classic = "functional ensemble", modalDance = "modal dance", drone = "ambient modal drone"
    case whimsy = "cosmic whimsy", aquatic = "aquatic dream", jungle = "jungle clockwork", lullaby = "starlit lullaby"
}
extension Session {
    func addDemo(_ demo: HarmonyDemo) {
        guard !running, !fault, tracks.count <= Self.maximumTracks-3 else { return }
        algorhythm.enabled = false
        if demo == .classic { addHarmonyDemo(); return }
        let family: DanceFamily
        let sounds: [InternalSound]
        switch demo {
        case .classic: return
        case .modalDance: family = .modalDance; sounds = [.velvetPulse,.consoleBass,.marimba]
        case .drone: family = .modalDrone; sounds = [.choir,.pad,.fmBell]
        case .whimsy: family = .whimsy; sounds = [.fmBell,.consoleBass,.velvetPulse]
        case .aquatic: family = .aquatic; sounds = [.choir,.consoleBass,.fmBell]
        case .jungle: family = .jungle; sounds = [.marimba,.consoleBass,.chipPluck]
        case .lullaby: family = .lullaby; sounds = [.fmBell,.choir,.marimba]
        }
        root = demo == .aquatic || demo == .drone ? 2 : 0
        scale = family.modal ? .minor : family.defaultScale
        bpm = demo == .drone ? 64 : demo == .aquatic ? 76 : demo == .lullaby ? 84 : demo == .modalDance ? 116 : 104
        harmony = HarmonySettings(); harmony.enabled = true; harmony.unit = .beats
        harmony.harmonicStyle = demo == .drone ? .drone : .modal
        harmony.steps = [ProgressionStep(symbol:"isus2",duration:16)]
        // Suspended tonic avoids competing functional changes under modal melodies.
        let first = tracks.count
        for (i,sound) in sounds.enumerated() {
            addInternal(sound)
            let index = tracks.count-1
            var c = DanceSettings(); c.family = family; c.collection = scale; c.response = 0; c.mode = .kurd
            c.part = i == 0 ? .lead : i == 1 ? .drone : .heterophony
            c.phrase = 4; c.bend = 0; c.variation = 0.15; c.ornament = 0.2
            c.drone = 0.95; c.intensity = 0.35; c.complexity = 0.3
            if demo == .modalDance { c.part = i == 0 ? .lead : i == 1 ? .ostinato : .response; c.response = 1; c.mode = .hijaz; c.complexity = 0.65; c.intensity = 0.65 }
            if demo == .drone { c.part = i < 2 ? .drone : .lead; c.drone = 1; c.intensity = 0.2; c.ornament = 0 }
            if demo == .jungle && i == 1 { c.part = .ostinato }
            tracks[index].dance = c
            tracks[index].low = i == 1 ? 36 : i == 2 ? 60 : 48
            tracks[index].high = i == 1 ? 55 : i == 2 ? 84 : 76
            if demo == .drone && i == 1 { tracks[index].dance?.fifth = true; tracks[index].low = 45; tracks[index].high = 57 } // fifth above the low D pedal
            tracks[index].internalSettings.level = i == 0 ? 0.32 : 0.22
            tracks[index].internalSettings.attack = [.drone,.aquatic].contains(demo) && i == 0 ? 0.28 : 0.015
            tracks[index].internalSettings.release = [.drone,.aquatic].contains(demo) ? 0.45 : 0.15
            tracks[index].internalSettings.decay = 0.35
            tracks[index].mix.reverb = demo == .aquatic || demo == .drone ? 0.35 : 0.12
            tracks[index].mix.pan = [0.35,0.5,0.65][i]
        }
        masterTrack = tracks[first].id
        message = "Added \(demo.rawValue): three software voices. Existing tracks kept; press play. Route individual parts to hardware in configuration."
    }
}
