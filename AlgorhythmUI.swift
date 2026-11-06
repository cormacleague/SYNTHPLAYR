import SwiftUI
import AppKit
private typealias AlgorithmState<Value> = SwiftUI.State<Value>

struct WeatherControls: View {
    @Binding var weather: Weather
    var body: some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:18),count:4),spacing:12) {
            weatherSlider("space",value:$weather.space)
            weatherSlider("warmth",value:$weather.warmth)
            weatherSlider("motion",value:$weather.motion)
            weatherSlider("tension",value:$weather.tension)
            weatherSlider("memory",value:$weather.memory)
            weatherSlider("density",value:$weather.density)
            weatherSlider("blur",value:$weather.blur)
        }
    }
    private func weatherSlider(_ name: String, value: Binding<Double>) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text("\(name) \(Int(value.wrappedValue*100))%").font(.caption.monospaced())
            Slider(value:value,in:0...1).accessibilityLabel(name)
        }
    }
}
struct AlgorhythmPanel: View {
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay
    @AlgorithmState private var expanded = false
    @AlgorithmState private var tab = 5
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("algorhythm").font(.headline.monospaced())
                Toggle("Beat",isOn:$session.algorhythm.beatSettings.enabled).toggleStyle(.switch)
                Toggle("Blur",isOn:$session.algorhythm.enabled).toggleStyle(.switch)
                Text("rhythm + ambient composer").font(.caption.monospaced()).foregroundColor(.secondary)
                Spacer()
                Button("reading") { session.ambientPreset(true) }
                Button("groove") { session.ambientPreset(false) }
                Button(expanded ? "less" : "controls") { expanded.toggle() }
            }
            if session.algorhythm.enabled {
                HStack {
                    Toggle("pause evolution",isOn:$session.algorhythm.paused)
                    Button("return home",action:session.returnEnsembleHome)
                    Button("chance now",action:session.chanceEnsemble).disabled(session.algorhythm.paused)
                    Text(display.ensembleResult).font(.caption).foregroundColor(.mint).lineLimit(2)
                }
                TimelineView(.periodic(from:.now,by:0.5)) { _ in
                    Text("\(display.ensembleScene) · \(Int(display.ensembleSeconds/60))m \(Int(display.ensembleSeconds)%60)s · density \(Int(display.ensembleWeather.density*100))% · tension \(Int(display.ensembleWeather.tension*100))% · blur \(Int(display.ensembleWeather.blur*100))%")
                        .font(.caption.monospaced()).foregroundColor(.secondary)
                }
            }
            if session.algorhythm.enabled {
                Text("harmony · " + (session.activeHarmony.enabled ? session.activeHarmony.steps.map(\.symbol).joined(separator:" → ") : "scale / free pitch"))
                    .font(.caption.monospaced()).foregroundColor(.mint)
                if session.algorhythm.scenesEnabled {
                    TimelineView(.periodic(from:.now,by:0.5)) { _ in
                        HStack(spacing:6) {
                            ForEach(session.algorhythm.scenes) { scene in
                                Text(scene.name).font(.caption).lineLimit(1).frame(maxWidth:.infinity).padding(6)
                                    .background(RoundedRectangle(cornerRadius:5).fill(scene.name == display.ensembleScene ? Color.teal.opacity(0.5) : Color.white.opacity(0.06)))
                            }
                        }
                    }
                }
            }
            if expanded {
                Picker("composer section",selection:$tab) {
                    Text("beat").tag(5);Text("weather & color").tag(0);Text("ensemble").tag(1);Text("chance").tag(2);Text("evolve & scenes").tag(3);Text("internal space").tag(4)
                }.pickerStyle(.segmented).labelsHidden()
                switch tab {
                case 5: BeatPanel(session:session)
                case 0: weather
                case 1: ensemble
                case 2: EnsembleChanceEditor(session:session,display:display)
                case 3: EvolutionEditor(session:session)
                default: effects
                }
            }
        }.padding(14).glassPanel().disabled(session.fault)
    }
    private var weather: some View {
        VStack(alignment:.leading,spacing:12) {
            WeatherControls(weather:$session.algorhythm.weather)
            MixSlider(label:"Blur effects movement",value:$session.algorhythm.blurEffectsAmount)
            Button("＋ Blur Waves",action:session.addBlurWaves).disabled(session.motions.count >= 8)
            Text("Weather adds gentle internal filter, pan, space and grain movement. Editable Blur Waves follow weather motion; manual Waves take priority.").font(.caption).foregroundColor(.secondary)
            HStack {
                ColorPicker("seed color",selection:Binding(get:{
                    let c=session.algorhythm.paletteRGB;return Color(red:c[0],green:c[1],blue:c[2])
                },set:{ color in
                    if let c=NSColor(color).usingColorSpace(.sRGB) { session.algorhythm.paletteRGB=[Double(c.redComponent),Double(c.greenComponent),Double(c.blueComponent)] }
                }),supportsOpacity:false).frame(width:170)
                Text("seed \(session.algorhythm.colorSeed)").font(.caption.monospaced())
                Button("use color as seed") { session.seed=session.algorhythm.colorSeed }.disabled(session.running)
                Text("color influence").font(.caption)
                Slider(value:$session.algorhythm.paletteAmount,in:0...1).frame(maxWidth:240)
            }
            Text("Color mapping: red ↔ blue shifts warmth; saturation raises tension and reduces space; brightness raises motion and density. Seed uses 8-bit sRGB. Applying a seed requires Stop; color influence stays live.")
                .font(.caption).foregroundColor(.secondary)
            Text("Blur softens internal attacks/releases and slows the feel. Internal space effects add audio diffusion. External synths receive notes/velocity; their own envelopes and effects determine their sound.")
                .font(.caption).foregroundColor(.secondary)
        }.padding(.top,8)
    }
    private var ensemble: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Picker("style",selection:$session.algorhythm.style) { ForEach(EnsembleStyle.allCases) { Text($0.rawValue).tag($0) } }
                Picker("theory",selection:$session.algorhythm.theory) { ForEach(TheoryMode.allCases) { Text($0.rawValue).tag($0) } }
                Picker("phrase bars",selection:$session.algorhythm.phraseBars) { ForEach([1,2,4,8,16],id:\.self) { Text("\($0)").tag($0) } }
                Text("swing");Slider(value:$session.algorhythm.swing,in:0...1).frame(width:140)
            }
            ForEach(Array(session.tracks.enumerated()),id:\.element.id) { i,t in
                HStack {
                    Text("\(i+1) · \(t.displayName)").frame(width:230,alignment:.leading)
                    Picker("role",selection:Binding(get:{session.algorhythm.roles[t.id] ?? .auto},set:{session.algorhythm.roles[t.id]=$0})) {
                        ForEach(AmbientRole.allCases) { Text($0.rawValue).tag($0) }
                    }.frame(width:190)
                    Text(t.locked || t.noise.frozen ? "protected by Lock / Freeze" : "follows ensemble").font(.caption).foregroundColor(.secondary)
                    Spacer()
                }
            }
            Text("The composer derives a temporary performance from your tracks; switching it off restores their musical settings. Manual roles, Lock and Freeze preserve track settings. Tonal/modal harmony uses chords wholly inside the selected scale; Phase8 stays slot-based. Four beats make one composer bar.")
                .font(.caption).foregroundColor(.secondary)
        }
    }
    private var effects: some View {
        VStack(alignment:.leading,spacing:12) {
            Toggle("internal effects",isOn:$session.algorhythm.effects.enabled)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4)) {
                parameter("reverb",value:$session.algorhythm.effects.reverb)
                parameter("filtered delay",value:$session.algorhythm.effects.delay)
                parameter("feedback",value:$session.algorhythm.effects.feedback)
                parameter("damping",value:$session.algorhythm.effects.damping)
                parameter("chorus",value:$session.algorhythm.effects.chorus)
                parameter("output level",value:$session.algorhythm.effects.level)
                VStack { Text("delay \(session.algorhythm.effects.delaySeconds,specifier:"%.2f") s").font(.caption);Slider(value:$session.algorhythm.effects.delaySeconds,in:0.05...2) }
            }
            Text("Effects process the internal stereo mix only. Feedback is bounded; Stop/Panic clears effect tails. Choose Filtered noise, Pink noise or Brown noise as an internal instrument for sound textures.").font(.caption).foregroundColor(.secondary)
        }
    }
    private func parameter(_ name:String,value:Binding<Double>) -> some View {
        VStack { Text(name).font(.caption);Slider(value:value,in:0...1).accessibilityLabel(name) }
    }
}

struct EnsembleChanceEditor: View {
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Toggle("coin gates change",isOn:$session.algorhythm.coin)
                Text("heads \(Int(session.algorhythm.headsProbability*100))%").font(.caption)
                Slider(value:$session.algorhythm.headsProbability,in:0...1).frame(width:160)
                Stepper("streak cap \(session.algorhythm.maximumStreak)",value:$session.algorhythm.maximumStreak,in:1...16)
                Stepper("cooldown \(session.algorhythm.cooldownPhrases) phrases",value:$session.algorhythm.cooldownPhrases,in:0...16)
            }
            HStack {
                Toggle("dice instead of wheel",isOn:$session.algorhythm.useDice)
                Button("chance now",action:session.chanceEnsemble).disabled(session.algorhythm.paused)
                Text("Automatic choices happen at phrase boundaries. Streak cap can override a 0%/100% coin bias.").font(.caption).foregroundColor(.secondary)
            }
            if session.algorhythm.useDice { dice } else { wheel }
        }
    }
    private var dice: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                DiceSelector(sides:$session.algorhythm.diceSides)
                Stepper("\(session.algorhythm.diceCount) dice",value:$session.algorhythm.diceCount,in:1...4)
                Picker("combine",selection:$session.algorhythm.diceCombine) { ForEach(DiceCombine.allCases) { Text($0.rawValue).tag($0) } }
            }
            Text("face weights (each die uses these weights)").font(.caption)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:5)) {
                ForEach(0..<session.algorhythm.diceSides,id:\.self) { i in
                    VStack { Text("\(i+1)").font(.caption);Slider(value:$session.algorhythm.faceWeights[i],in:0...10) }
                }
            }
            Text("explicit total → action mappings").font(.caption)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4)) {
                ForEach(Array(session.algorhythm.diceRange),id:\.self) { total in
                    Picker("\(total)",selection:$session.algorhythm.diceActions[total]) { ForEach(EnsembleAction.allCases) { Text($0.rawValue).tag($0) } }
                }
            }
        }
    }
    private var wheel: some View {
        HStack(alignment:.top,spacing:20) {
            EnsembleWheel(session:session).frame(width:170,height:170)
            VStack(alignment:.leading) {
                HStack { Text("avoid repeats");Slider(value:$session.algorhythm.repeatPenalty,in:0...1).frame(width:180) }
                ForEach(Array(session.algorhythm.wheel.enumerated()),id:\.element.id) { i,s in
                    HStack {
                        Text("\(i+1)").font(.caption.monospaced())
                        Picker("action",selection:$session.algorhythm.wheel[i].action) { ForEach(EnsembleAction.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden().frame(width:150)
                        Text("weight \(s.weight,specifier:"%.1f")").font(.caption)
                        Slider(value:$session.algorhythm.wheel[i].weight,in:0...10).frame(width:120)
                        Text("min tension").font(.caption)
                        Slider(value:$session.algorhythm.wheel[i].minimumTension,in:0...1).frame(width:100)
                        let weights=session.ensemble.probabilities(session.algorhythm)
                        Text("\(Int(weights[i]*100))%").font(.caption.monospaced()).frame(width:40)
                        Button("−") { session.algorhythm.wheel.remove(at:i) }.disabled(session.algorhythm.wheel.count <= 1)
                    }
                }
                Button("＋ segment") { session.algorhythm.wheel.append(ChanceSegment()) }.disabled(session.algorhythm.wheel.count >= 16)
                Text("Shown odds include conditions and repeat avoidance. Zero eligible weight means Stay. These are ensemble actions; per-note chance remains in its own panel.").font(.caption).foregroundColor(.secondary)
            }
        }
    }
}
struct EnsembleWheel: View {
    @ObservedObject var session:Session
    var body:some View {
        TimelineView(.periodic(from:.now,by:0.5)) { _ in
            Canvas { context,size in
                let weights=session.ensemble.probabilities(session.algorhythm)
                let center=CGPoint(x:size.width/2,y:size.height/2);let radius=min(size.width,size.height)/2-4
                var start = -Double.pi/2
                for (i,weight) in weights.enumerated() where weight > 0 {
                    let end=start+weight*2*Double.pi
                    var path=Path();path.move(to:center);path.addArc(center:center,radius:radius,startAngle:.radians(start),endAngle:.radians(end),clockwise:false);path.closeSubpath()
                    context.fill(path,with:.color(Color(hue:Double(i)/Double(weights.count),saturation:0.55,brightness:0.65)))
                    if session.ensemble.lastSegment == i { context.stroke(path,with:.color(.white),lineWidth:3) }
                    let middle=(start+end)/2
                    context.draw(Text("\(i+1)").font(.caption.bold()).foregroundColor(.white),at:CGPoint(x:center.x+cos(middle)*radius*0.7,y:center.y+sin(middle)*radius*0.7))
                    start=end
                }
            }
        }.accessibilityLabel("Ensemble probability wheel; highlighted segment is the last selected result")
    }
}
struct EvolutionEditor: View {
    @ObservedObject var session:Session
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Toggle("evolve",isOn:$session.algorhythm.evolve)
                Picker("source",selection:$session.algorhythm.source) { ForEach(DriftSource.allCases) { Text($0.rawValue).tag($0) } }
                Text("cycle \(session.algorhythm.periodMinutes,specifier:"%.1f") min").font(.caption)
                Slider(value:$session.algorhythm.periodMinutes,in:0.25...60).frame(width:180)
                Text("depth");Slider(value:$session.algorhythm.depth,in:0...1).frame(width:120)
            }
            HStack {
                Toggle("tone",isOn:$session.algorhythm.evolveTone)
                Toggle("density",isOn:$session.algorhythm.evolveDensity)
                Toggle("tension",isOn:$session.algorhythm.evolveTension)
                Text("independent ↔ shared motion").font(.caption)
                Slider(value:$session.algorhythm.correlation,in:0...1).frame(width:200)
            }
            HStack {
                Text("fade after \(Int(session.algorhythm.fadeMinutes)) min (0 = off)").font(.caption)
                Slider(value:$session.algorhythm.fadeMinutes,in:0...240,step:1).frame(width:240)
                Text("fade length \(Int(session.algorhythm.fadeDuration)) s").font(.caption)
                Slider(value:$session.algorhythm.fadeDuration,in:5...120).frame(width:180)
            }
            Toggle("scene journey",isOn:$session.algorhythm.scenesEnabled)
            ForEach(Array(session.algorhythm.scenes.enumerated()),id:\.element.id) { i,scene in
                DisclosureGroup {
                    WeatherControls(weather:$session.algorhythm.scenes[i].weather)
                    Button("copy home weather here") { session.algorhythm.scenes[i].weather=session.algorhythm.weather }
                } label: {
                    HStack {
                        TextField("scene",text:$session.algorhythm.scenes[i].name).frame(width:150)
                        Text("\(scene.minutes,specifier:"%.1f") min").font(.caption)
                        Slider(value:$session.algorhythm.scenes[i].minutes,in:0.25...60).frame(width:180)
                        Button("−") { session.algorhythm.scenes.remove(at:i) }.disabled(session.algorhythm.scenes.count<=1)
                    }
                }
            }
            Button("＋ scene") { session.algorhythm.scenes.append(AmbientScene(name:"New scene",weather:session.algorhythm.weather)) }.disabled(session.algorhythm.scenes.count>=8)
            Text("Scenes loop in order and blend weather gradually. Pause holds evolution and scene time while notes continue. Return Home restores the home macros and resets motif variation. Sleep pauses elapsed development rather than jumping through missed scenes.").font(.caption).foregroundColor(.secondary)
        }
    }
}
