import Foundation

enum EnsembleStyle: String, CaseIterable, Identifiable, Codable {
    case ambient = "Ambient", groove = "Groove", interlock = "Interlock", soundArt = "Sound art"
    var id: Self { self }
}
enum TheoryMode: String, CaseIterable, Identifiable, Codable {
    case modal = "Drone / modal", tonal = "Tonal", scale = "Scale-aware", free = "Free"
    var id: Self { self }
}
enum AmbientRole: String, CaseIterable, Identifiable, Codable {
    case auto = "Auto", manual = "Manual", drone = "Drone", cloud = "Cloud", bloom = "Bloom", drift = "Drift"
    case dust = "Dust", visitor = "Visitor", bass = "Bass", kick = "Kick", snare = "Snare", hats = "Hats"
    var id: Self { self }
}
enum DriftSource: String, CaseIterable, Identifiable, Codable {
    case smooth = "Smooth random", walk = "Bounded walk", home = "Home-seeking", pink = "Multi-scale noise", impulse = "Sparse impulses"
    var id: Self { self }
}
enum EnsembleAction: String, CaseIterable, Identifiable, Codable {
    case stay = "Stay", vary = "Vary motif", chord = "New harmony", brighten = "Brighten", darken = "Darken"
    case thicken = "Thicken", thin = "Thin", home = "Return home", rest = "Make space", scene = "Next scene"
    var id: Self { self }
}
enum DiceCombine: String, CaseIterable, Identifiable, Codable {
    case sum = "Sum", highest = "Keep highest", lowest = "Keep lowest"
    var id: Self { self }
}
struct Weather: Codable, Equatable {
    var space = 0.65, warmth = 0.65, motion = 0.25, tension = 0.2, memory = 0.8, density = 0.35, blur = 0.6
    var values: [Double] { [space,warmth,motion,tension,memory,density,blur] }
    func blended(with b: Weather, amount t: Double) -> Weather {
        let t = unit(t)
        func blend(_ a: Double,_ b: Double) -> Double { a + (b-a)*t }
        return Weather(space:blend(space,b.space),warmth:blend(warmth,b.warmth),motion:blend(motion,b.motion),
            tension:blend(tension,b.tension),memory:blend(memory,b.memory),density:blend(density,b.density),blur:blend(blur,b.blur))
    }
}
struct ChanceSegment: Codable, Identifiable, Equatable {
    var id = UUID()
    var action = EnsembleAction.vary
    var weight = 1.0
    var minimumTension = 0.0
}
struct AmbientScene: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = "Still"
    var minutes = 3.0
    var weather = Weather()
}
struct AlgorhythmSettings: Codable, Equatable {
    var beat: BeatSettings? = nil
    var blurEffects: Double? = nil
    var blurEffectsAmount: Double { get { blurEffects ?? 0.35 } set { blurEffects = newValue } }
    var enabled = false
    var paused = false
    var style = EnsembleStyle.ambient
    var theory = TheoryMode.modal
    var weather = Weather()
    var roles: [UUID: AmbientRole] = [:]
    var phraseBars = 4
    var evolve = true
    var periodMinutes = 8.0
    var depth = 0.2
    var source = DriftSource.home
    var correlation = 0.65
    var evolveTone = true, evolveDensity = true, evolveTension = true
    var swing = 0.0
    var coin = true
    var headsProbability = 0.65
    var maximumStreak = 3
    var cooldownPhrases = 1
    var useDice = false
    var diceCount = 2
    var diceSides = 6
    var diceCombine = DiceCombine.sum
    var faceWeights = Array(repeating: 1.0, count: 20)
    var diceActions = (0...80).map { EnsembleAction.allCases[$0 % EnsembleAction.allCases.count] }
    var repeatPenalty = 0.65
    var wheel = [ChanceSegment(action:.stay,weight:3),ChanceSegment(action:.vary,weight:3),ChanceSegment(action:.chord,weight:1),
        ChanceSegment(action:.brighten),ChanceSegment(action:.darken),ChanceSegment(action:.thin),ChanceSegment(action:.home),ChanceSegment(action:.scene,weight:0.5)]
    var scenesEnabled = false
    var scenes = [AmbientScene(), AmbientScene(name:"Gathering",minutes:3,weather:Weather(space:0.4,warmth:0.55,motion:0.4,tension:0.4,memory:0.7,density:0.55,blur:0.5)),
        AmbientScene(name:"Open",minutes:4,weather:Weather(space:0.5,warmth:0.45,motion:0.35,tension:0.25,memory:0.8,density:0.45,blur:0.7)),AmbientScene(name:"Dissolving",minutes:3,weather:Weather(space:0.85,warmth:0.8,motion:0.1,tension:0.05,memory:0.9,density:0.15,blur:0.85))]
    var paletteRGB = [0.2,0.65,0.75]
    var paletteAmount = 0.0
    var effects = AtmosphereEffects()
    var fadeMinutes = 0.0
    var fadeDuration = 30.0
    var diceRange: ClosedRange<Int> { diceCombine == .sum ? diceCount...(diceCount*diceSides) : 1...diceSides }
}

struct EnsemblePart {
    var role: AmbientRole
    var mask: [Bool]?
    var intervalBeats = 0.25
    var motif = [0,2,4,1,0,3,2,0]
}

struct AlgorhythmRuntime {
    var random = PhraseRandom()
    var driftRandom = PhraseRandom()
    var modulationSeed: UInt64 = 1
    var seconds = 0.0
    var lastWall: Double?
    var phrase = -1
    var generation = 0
    var parts: [UUID: EnsemblePart] = [:]
    var harmony: HarmonySettings?
    var result = "Ready — decisions happen at phrase boundaries."
    var lastSegment: Int?
    var lastCoin: Bool?
    var streak = 0
    var lastActionPhrase = -1000
    var selectedScene = 0
    var sceneStart = 0.0
    var previousWeather = Weather()
    var currentWeather = Weather()
    var actionWeather = Weather()
    var lastNoiseStep = -1
    var drift = 0.5
    var wheelProbabilities: [Double] = []
    var pendingAction: EnsembleAction?
    var lastKey = -1
    var lastScale = Scale.minor
    var lastConfig: AlgorhythmSettings?

    mutating func reset(seed: Int, weather: Weather) {
        self = Self();random = PhraseRandom(state: UInt64(clamping:seed) ^ 0x414C474F)
        modulationSeed=UInt64(clamping:seed) ^ 0x4E4F495345
        driftRandom=PhraseRandom(state:modulationSeed)
        previousWeather=weather;currentWeather=weather;actionWeather=weather
    }
    mutating func advanceTime(wall: Double, paused: Bool) {
        if let lastWall, !paused { seconds += min(1,max(0,wall-lastWall)) }
        lastWall=wall // Sleep doesn't fast-forward hours of control changes.
    }
    func probabilities(_ config: AlgorhythmSettings) -> [Double] {
        let weights = config.wheel.enumerated().map { i,s in
            s.minimumTension > currentWeather.tension ? 0 : s.weight * (i == lastSegment ? 1-config.repeatPenalty : 1)
        }
        let total=weights.reduce(0,+)
        return weights.map { total > 0 ? $0/total : 0 }
    }
    mutating func choose(_ config: AlgorhythmSettings, forced: Bool = false) -> EnsembleAction {
        wheelProbabilities=probabilities(config)
        if !forced {
            guard phrase-lastActionPhrase >= config.cooldownPhrases else { result="Cooling down · keep this phrase";return .stay }
            if config.coin {
                var heads = Double.random(in:0..<1,using:&random) < config.headsProbability
                if streak >= config.maximumStreak, let lastCoin { heads = !lastCoin }
                streak = heads == lastCoin ? streak+1 : 1; lastCoin=heads
                if !heads { result="Coin: tails → stay";return .stay }
            }
        }
        lastActionPhrase=phrase
        if config.useDice {
            let rolls=(0..<config.diceCount).map { _ in ChanceState.weighted(Array(config.faceWeights.prefix(config.diceSides)),random:&random)+1 }
            let outcome = config.diceCombine == .sum ? rolls.reduce(0,+) : config.diceCombine == .highest ? rolls.max()! : rolls.min()!
            let action=config.diceActions[outcome]
            result="Dice \(rolls.map(String.init).joined(separator:" + ")) → \(outcome): \(action.rawValue)"
            return action
        }
        guard wheelProbabilities.contains(where: { $0 > 0 }) else { result="Wheel: no eligible segments → stay";return .stay }
        let index=ChanceState.weighted(wheelProbabilities,random:&random)
        lastSegment=index
        result="Wheel \(index+1): \(config.wheel[index].action.rawValue)"
        return config.wheel[index].action
    }
    mutating func act(_ action: EnsembleAction, config: AlgorhythmSettings) {
        switch action {
        case .vary, .chord: generation += 1
        case .brighten: actionWeather.warmth=unit(actionWeather.warmth-0.1)
        case .darken: actionWeather.warmth=unit(actionWeather.warmth+0.1)
        case .thicken: actionWeather.density=unit(actionWeather.density+0.1)
        case .thin, .rest: actionWeather.density=unit(actionWeather.density-0.1);actionWeather.space=unit(actionWeather.space+0.1)
        case .home: actionWeather=config.weather;generation=0
        case .scene:
            if config.scenesEnabled && !config.scenes.isEmpty { previousWeather=currentWeather;selectedScene=(selectedScene+1)%config.scenes.count;sceneStart=seconds }
        case .stay: break
        }
    }
    mutating func weather(_ config: AlgorhythmSettings) -> Weather {
        var base=actionWeather
        if config.scenesEnabled, !config.scenes.isEmpty {
            selectedScene=min(selectedScene,config.scenes.count-1)
            let scene=config.scenes[selectedScene]
            let age=seconds-sceneStart
            if age >= scene.minutes*60 {
                previousWeather=currentWeather;sceneStart=seconds;selectedScene=(selectedScene+1)%config.scenes.count
            }
            let target=config.scenes[selectedScene].weather
            let transition=min(60,config.scenes[selectedScene].minutes*60*0.25)
            base=previousWeather.blended(with:target,amount:(seconds-sceneStart)/max(1,transition))
            base.warmth=unit(base.warmth+actionWeather.warmth-config.weather.warmth)
            base.density=unit(base.density+actionWeather.density-config.weather.density)
            base.space=unit(base.space+actionWeather.space-config.weather.space)
        }
        if config.evolve {
            let step=Int(seconds / max(0.2,config.periodMinutes*60/64))
            if step != lastNoiseStep {
                let first=max(lastNoiseStep+1,step-255)
                if first <= step {
                    for _ in first...step {
                        let delta=Double.random(in:-0.15...0.15,using:&driftRandom)
                        drift=unit(drift+delta+(config.source == .home ? (0.5-drift)*0.12 : 0))
                    }
                }
                lastNoiseStep=step
            }
            let phase=seconds/max(1,config.periodMinutes*60)
            func smooth(_ frequency: Double,_ salt: UInt64) -> Double {
                let p=phase*frequency;let index=UInt64(max(0,floor(p)));let t=p-floor(p)
                var a=PhraseRandom(state: modulationSeed &+ salt &+ index),b=PhraseRandom(state:modulationSeed &+ salt &+ index &+ 1)
                let x=Double.random(in:0...1,using:&a),y=Double.random(in:0...1,using:&b)
                return x+(y-x)*t*t*(3-2*t)
            }
            let value: Double
            switch config.source {
            case .walk,.home:value=drift
            case .smooth:value=smooth(4,42)
            case .pink:value=(smooth(1,17)+smooth(2,31)*0.5+smooth(4,57)*0.25)/1.75
            case .impulse:value=smooth(8,93)>0.8 ? 1 : 0.5
            }
            let d=(value-0.5)*2*config.depth
            if config.evolveDensity { base.density=unit(base.density+d) }
            if config.evolveTone { base.warmth=unit(base.warmth-d) }
            if config.evolveTension { base.tension=unit(base.tension+d*0.5) }
        }
        return base.blended(with:config.colorWeather,amount:config.paletteAmount)
    }
    static func role(_ track: Track, config: AlgorhythmSettings, index: Int) -> AmbientRole {
        let requested=config.roles[track.id] ?? .auto
        if requested != .auto { return requested }
        switch track.internalSettings.sound {
        case .kick:return .kick
        case .snare,.clap:return .snare
        case .hat,.openHat,.shaker:return .hats
        case .noise,.pinkNoise,.brownNoise:return .dust
        case .bass,.chipBass,.consoleBass:return .bass
        case .pad,.choir:return .drone
        default:return config.style == .groove ? .drift : [.cloud,.bloom,.drift,.visitor][index%4]
        }
    }
    static func mask(role: AmbientRole, style: EnsembleStyle, density: Double, index: Int) -> [Bool] {
        let hits: [Int]
        switch role {
        case .kick: hits = style == .groove ? [0,8,10] : [0,10]
        case .snare:hits = [4,12]
        case .hats:hits = density > 0.6 ? Array(0..<16) : [2,6,10,14]
        case .bass:hits = [0,8,10]
        case .drone:hits = [0]
        case .bloom:hits = [index%4*4]
        case .visitor:hits = [6,14]
        default:
            let count=max(1,Int(2+density*7))
            let ring=Ring(steps:16,hits:count,rotation:(index*3)%16)
            return (0..<16).map { step in
                ring.contains(step) && (style != .interlock || (step+index)%3 != 0)
            }
        }
        return (0..<16).map { hits.contains($0) }
    }
    static func motif(seed: UInt64, previous: [Int], memory: Double, tension: Double) -> [Int] {
        var random=PhraseRandom(state:seed);var position=0;var result:[Int]=[]
        for step in 0..<8 {
            if Double.random(in:0...1,using:&random)<memory { position=previous[step] }
            else {
                let moves=[-2,-1,0,1,2,4]
                let choice=ChanceState.weighted([tension,3,2,3,tension,tension*0.5],random:&random)
                position=min(7,max(0,position+moves[choice]))
            }
            result.append(position)
        }
        result[7]=0 // Phrase landing; the role maps this to a scale/chord pool.
        return result
    }
    static func progression(key: Int, scale: Scale, theory: TheoryMode, tension: Double, seed: UInt64) -> HarmonySettings? {
        guard theory == .tonal || theory == .modal else { return nil }
        let names=["C","C#","D","Eb","E","F","F#","G","Ab","A","Bb","B"]
        let allowed=Set(scale.degrees.map { pitchClass(key+$0) })
        var candidates:[Chord]=[]
        for degree in scale.degrees {
            for quality: ChordQuality in [.major7,.minor7,.dominant7,.major,.minor,.sus2,.sus4,.diminished] {
                let c=Chord(root:pitchClass(key+degree),quality:quality)
                if Set(c.pitchClasses).isSubset(of:allowed) { candidates.append(c);break }
            }
        }
        guard !candidates.isEmpty else { return nil }
        let suffix:[ChordQuality:String]=[.major7:"maj7",.minor7:"m7",.dominant7:"7",.major:"",.minor:"m",.sus2:"sus2",.sus4:"sus4",.diminished:"dim"]
        var rng=PhraseRandom(state:seed);var previous=key;var steps:[ProgressionStep]=[]
        for i in 0..<4 {
            let weights=candidates.map { chord -> Double in
                if i == 0 || i == 3 { return chord.root == key ? 12 : 0.1 }
                let distance=pitchClass(chord.root-previous)
                if theory == .modal { return chord.root == key ? 6 : distance == 5 || distance == 7 ? 3 : 0.5 }
                return distance == 5 ? 6 : distance == 7 ? 3 : chord.root == previous ? 0.5 : 1+tension*2
            }
            let c=candidates[ChanceState.weighted(weights,random:&rng)];previous=c.root
            steps.append(ProgressionStep(symbol:names[c.root]+suffix[c.quality]!,duration:8))
        }
        var h=HarmonySettings();h.enabled=true;h.unit = .beats;h.style = .smooth;h.steps=steps;return h
    }
}

extension AlgorhythmSettings {
    func validate(trackIDs: Set<UUID>) throws {
        func require(_ ok: Bool) throws { if !ok { throw HarmonyError.file("Invalid Algorhythm settings.") } }
        func unitValues(_ values:[Double]) -> Bool { values.allSatisfy { $0.isFinite && (0...1).contains($0) } }
        let b=beatSettings
        try require(unitValues([b.probability,b.swing]) && b.roles.count <= 16 && b.roles.keys.allSatisfy { trackIDs.contains($0) })
        try require(unitValues([effects.masterVolume ?? 1, blurEffectsAmount]))
        try require(unitValues(weather.values+[depth,correlation,swing,headsProbability,repeatPenalty,paletteAmount]))
        try require(paletteRGB.count == 3 && unitValues(paletteRGB))
        try require([1,2,4,8,16].contains(phraseBars) && periodMinutes.isFinite && (0.25...60).contains(periodMinutes))
        try require((1...16).contains(maximumStreak) && (0...16).contains(cooldownPhrases))
        try require((1...4).contains(diceCount) && [4,6,8,10,12,20].contains(diceSides))
        try require(faceWeights.count == 20 && faceWeights.allSatisfy { $0.isFinite && (0...10).contains($0) } && diceActions.count == 81)
        try require((1...16).contains(wheel.count) && Set(wheel.map(\.id)).count == wheel.count)
        for s in wheel { try require(s.weight.isFinite && (0...10).contains(s.weight) && unitValues([s.minimumTension])) }
        try require((1...8).contains(scenes.count) && Set(scenes.map(\.id)).count == scenes.count)
        for s in scenes { try require(s.name.count <= 64 && s.minutes.isFinite && (0.25...60).contains(s.minutes) && unitValues(s.weather.values)) }
        try require(roles.count <= 16 && roles.keys.allSatisfy { trackIDs.contains($0) })
        try require(fadeMinutes.isFinite && (0...240).contains(fadeMinutes) && fadeDuration.isFinite && (5...120).contains(fadeDuration))
        try require(unitValues([effects.reverb,effects.delay,effects.feedback,effects.damping,effects.chorus,effects.level]))
        try require(effects.delaySeconds.isFinite && (0.05...2).contains(effects.delaySeconds))
    }
    var colorSeed: Int {
        let bytes=paletteRGB.map { UInt32((unit($0)*255).rounded()) }
        var hash:UInt32=2166136261
        for byte in bytes { hash=(hash ^ byte) &* 16777619 }
        return Int(hash%1_000_000)
    }
    var colorWeather: Weather {
        let r=paletteRGB[0],g=paletteRGB[1],b=paletteRGB[2]
        let high=max(r,max(g,b)),low=min(r,min(g,b))
        let saturation=high == 0 ? 0 : (high-low)/high
        return Weather(space:1-saturation,warmth:unit(0.5+(r-b)*0.5),motion:high*0.65,
            tension:saturation*0.6,memory:1-saturation*0.5,density:high*0.65,blur:1-saturation*0.5)
    }
}
