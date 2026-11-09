import SwiftUI
private typealias HarmonyState<Value> = SwiftUI.State<Value>

struct HarmonyPanel: View {
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay
    @HarmonyState private var expanded = false
    @HarmonyState private var progressionText = "Em7 Cmaj7 Gmaj7 D7"
    @HarmonyState private var inputError = ""
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Toggle("follow progression", isOn: $session.harmony.enabled)
                    Picker("advance by", selection: $session.harmony.unit) {
                        ForEach(HarmonicUnit.allCases) { Text($0.rawValue).tag($0) }
                    }.frame(width: 180)
                    Toggle("loop", isOn: $session.harmony.loop)
                    Picker("voicing", selection: $session.harmony.style) {
                        ForEach(VoicingStyle.allCases) { Text($0.rawValue).tag($0) }
                    }.frame(width: 170)
                    Stepper("transpose \(session.harmony.transpose)", value: $session.harmony.transpose, in: -12...12)
                    Button("next chord", action: session.advanceHarmony)
                }
                HStack {
                    Picker("harmonic style", selection: Binding(get: { session.harmony.harmonicStyle ?? .functional }, set: { style in
                        session.harmony.harmonicStyle = style
                        switch style {
                        case .functional: progressionText = "I IV V7 I"
                        case .modal: progressionText = "i IV i bVII"
                        case .plateau: progressionText = "i bVI bIII bVII"
                        case .drone: progressionText = "Isus2"
                        }
                        applyText()
                    })) {
                        ForEach(HarmonicStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Text("harmonic movement")
                    Slider(value: Binding(get: { session.harmony.movement ?? 1 }, set: { session.harmony.movement = $0 }), in: 0...1)
                }
                HStack {
                    TextField("chord symbols or Roman numerals", text: $progressionText)
                    Button("apply progression") { applyText() }
                    Menu("presets") {
                        Button("E minor · Em7 Cmaj7 Gmaj7 D7") {
                            session.root = 4; session.scale = .minor; progressionText = "Em7 Cmaj7 Gmaj7 D7"; applyText()
                        }
                        Button("jazz · ii7 V7 Imaj7") { progressionText = "ii7 V7 Imaj7"; applyText() }
                        Button("modal · i bVII IV i") { progressionText = "i bVII IV i"; applyText() }
                        Button("suspended · Csus2 Fsus4 G7 Cmaj7") { progressionText = "Csus2 Fsus4 G7 Cmaj7"; applyText() }
                    }
                }
                ForEach(Array(session.harmony.steps.enumerated()), id: \.element.id) { index, step in
                    HStack {
                        Circle().fill(session.harmony.enabled && display.chordIndex == index ? Color.mint : Color.gray.opacity(0.3)).frame(width: 7, height: 7)
                        Text("\(index + 1)").font(.caption.monospaced())
                        TextField("chord", text: $session.harmony.steps[index].symbol).frame(width: 100)
                        Stepper("\(step.duration) \(session.harmony.unit.rawValue)", value: $session.harmony.steps[index].duration, in: 1...64).frame(width: 180)
                        Stepper("inversion \(step.inversion)", value: $session.harmony.steps[index].inversion, in: 0...3).frame(width: 160)
                        Button("↑") { session.harmony.steps.swapAt(index,index - 1) }.disabled(index == 0).accessibilityLabel("move chord up")
                        Button("↓") { session.harmony.steps.swapAt(index,index + 1) }.disabled(index == session.harmony.steps.count - 1).accessibilityLabel("move chord down")
                        Button("−") { session.harmony.steps.remove(at: index) }.disabled(session.harmony.steps.count == 1).accessibilityLabel("remove chord")
                        Spacer()
                    }
                }
                HStack {
                    Button("＋ chord · \(ChordSuggestion.next(session.harmony,key:session.root,scale:session.scale).symbol.lowercased())") {
                        session.harmony.steps.append(ChordSuggestion.next(session.harmony,key:session.root,scale:session.scale))
                    }.help("Suggests a chord using the key, recent chords, shared tones and harmonic style; edit the result freely.").disabled(session.harmony.steps.count >= 32)
                    Text("choose bass roots, chord tones, arpeggio or chord voicing on each synth").font(.caption).foregroundColor(.secondary)
                }
                if !inputError.isEmpty { Text(inputError).font(.caption).foregroundColor(.orange) }
                if !session.harmonyError.isEmpty { Text(session.harmonyError).font(.caption).foregroundColor(.orange) }
                Text("absolute symbols keep their named roots; Roman numerals follow key/mode. Chord tones may lie outside the scale. Phase8 and drums retain their slot/rhythm behavior.")
                    .font(.caption).foregroundColor(.secondary)
            }.padding(.top, 10)
        } label: {
            let index = min(display.chordIndex, max(0,session.harmony.steps.count - 1))
            Text("harmony · \(session.harmony.enabled && !session.harmony.steps.isEmpty ? session.harmony.steps[index].symbol : "independent")")
                .font(.headline.monospaced())
        }.padding(12).glassPanel()
            .disabled(session.fault)
    }
    private func applyText() {
        let symbols = progressionText.replacingOccurrences(of: "→", with: " ").replacingOccurrences(of: ",", with: " ").split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !symbols.isEmpty, symbols.count <= 32 else { inputError = "enter 1–32 chords"; return }
        do {
            for symbol in symbols { _ = try Chord.parse(symbol, key: session.root, scale: session.scale) }
            session.harmony.steps = symbols.map { ProgressionStep(symbol: $0) }
            session.harmony.cursor = 0
            let time = session.engine.musicalTime
            session.harmony.anchor = session.harmony.unit == .turns ? Double(time.turns) : time.beats
            session.harmony.enabled = true
            inputError = ""
        } catch { inputError = error.localizedDescription }
    }
}

struct TurnSequencer: View {
    @HarmonyState private var expanded = true
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay
    @HarmonyState private var selected: Int? = nil
    @HarmonyState private var page = 0
    @HarmonyState private var follow = true
    private var current: Int { display.turns + 1 }
    private var first: Int { (follow ? (current - 1) / 16 : page) * 16 + 1 }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { expanded.toggle() } label: {
                    Label("turn sequencer", systemImage: expanded ? "chevron.down" : "chevron.right")
                        .font(.headline.monospaced())
                }.buttonStyle(.plain).accessibilityValue(expanded ? "Expanded" : "Collapsed")
                Text(session.running ? "playing turn \(current)" : "next: turn \(current)").font(.caption).foregroundColor(.mint)
                Spacer()
                Button("Autodice", action: session.addAutodice).disabled(session.fault || session.turnEvents.count >= 32)
                    .help("Add up to six repeating musical dice; existing events stay intact. Edit in Turns.")
                Toggle("follow", isOn: $follow)
                Button("←") { page = max(0,(first - 1) / 16 - 1); follow = false }.accessibilityLabel("previous sixteen turns")
                Text("\(first)–\(first + 15)").font(.caption.monospaced())
                Button("→") { page = (first - 1) / 16 + 1; follow = false }.accessibilityLabel("next sixteen turns")
            }
            if expanded {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 16), spacing: 6) {
                ForEach(first..<(first + 16), id: \.self) { turn in
                    let events = session.turnEvents.filter { $0.enabled && $0.due(turn) }
                    Button { selected = turn } label: {
                        VStack(spacing: 5) {
                            Text("\(turn)").font(.caption.monospaced().bold())
                            Text(chord(turn)).font(.system(size: 10, design: .monospaced)).lineLimit(1)
                            if let die = events.first(where: { $0.action.isDice }) {
                                DiceIcon(sides: die.diceSides).frame(width: 28,height: 28)
                            } else {
                                Image(systemName: events.isEmpty ? "minus" : "sparkles").frame(height: 28)
                                    .foregroundColor(events.isEmpty ? .secondary : .orange)
                            }
                            Text(events.isEmpty ? "—" : "\(events.count) event\(events.count == 1 ? "" : "s")").font(.system(size: 9))
                        }.frame(maxWidth: .infinity).padding(.vertical,8)
                            .background(RoundedRectangle(cornerRadius: 7).fill(turn == current ? Color.teal.opacity(0.3) : Color.black.opacity(0.25)))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(turn == selected ? Color.orange : turn == current ? Color.mint : .white.opacity(0.1)))
                    }.buttonStyle(.plain).accessibilityLabel("turn \(turn), \(chord(turn)), \(events.count) scheduled events")
                }
            }
            if let turn=selected {
                let events=session.turnEvents.filter { $0.enabled && $0.due(turn) }
                HStack(alignment: .top) {
                    Text("at end of turn \(turn)").font(.caption.bold())
                    if events.isEmpty { Text("no scheduled events").font(.caption).foregroundColor(.secondary) }
                    ForEach(events) { event in
                        Text("\(event.action.rawValue)\(event.action.isDice ? " d\(event.diceSides)" : "") · \(Int(event.probability * 100))%")
                            .font(.caption).padding(4).background(Color.white.opacity(0.06)).cornerRadius(4)
                    }
                    Spacer()
                    Button("＋ d6 here") {
                        session.turnEvents.append(TurnEvent(every: 16, offset: turn, action: .rollDice))
                    }.disabled(turn > 127 || session.turnEvents.count >= 32 || session.fault)
                        .help("schedule a d6 at this turn, repeating every 16 turns; edit it in turns below")
                }
            }
            Text("boxes show turns; markers fire at each turn’s end. Chords show the planned progression at turn start; live rolls/edits may change it.")
                .font(.caption2).foregroundColor(.secondary)
            }
        }.padding(12).glassPanel()
    }
    private func chord(_ turn: Int) -> String {
        guard session.activeHarmony.enabled, !session.activeHarmony.steps.isEmpty else { return "" }
        let units = session.activeHarmony.unit == .turns ? Double(turn - 1) : Double(turn - 1) * session.masterLength
        return session.activeHarmony.steps[session.activeHarmony.index(at: units)].symbol
    }
}

struct ChancePanel: View {
    @ObservedObject var session: Session
    @HarmonyState private var expanded = false
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Toggle("enable note decisions", isOn: $session.decision.enabled)
                    Toggle("coin → action / die", isOn: $session.decision.coin)
                    DiceSelector(sides: $session.decision.sides)
                    Text("enable ‘use coin / dice chain’ on each participating track").font(.caption).foregroundColor(.secondary)
                }
                if session.decision.coin {
                    HStack {
                        ZStack {
                            Circle().fill(LinearGradient(colors:[.yellow.opacity(0.7),.orange.opacity(0.35)],startPoint:.topLeading,endPoint:.bottomTrailing))
                            Text("H").font(.title2.monospaced().bold())
                        }.frame(width:40,height:40)
                        VStack(alignment:.leading) {
                            Text("heads \(Int(session.decision.headsProbability * 100))% / tails \(100 - Int(session.decision.headsProbability * 100))%").font(.caption)
                            Slider(value:$session.decision.headsProbability,in:0...1).accessibilityLabel("heads probability")
                        }.frame(maxWidth:250)
                        Picker("heads",selection:$session.decision.heads) { ForEach(DecisionAction.allCases.filter { $0 != .degree }) { Text($0.rawValue).tag($0) } }
                        Picker("tails",selection:$session.decision.tails) { ForEach(DecisionAction.allCases.filter { $0 != .degree }) { Text($0.rawValue).tag($0) } }
                    }
                }
                Text("die face mappings · every face selects an explicit action").font(.caption)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:8) {
                    ForEach(0..<session.decision.sides,id:\.self) { face in
                        VStack(alignment:.leading,spacing:4) {
                            HStack {
                                Text("\(face + 1)").font(.caption.monospaced().bold()).foregroundColor(.mint)
                                Picker("face \(face + 1)",selection:$session.decision.faces[face]) {
                                    ForEach(DecisionAction.faces) { Text($0.rawValue).tag($0) }
                                }.labelsHidden()
                            }
                            if session.decision.faces[face] == .degree {
                                Stepper("degree \(session.decision.degrees[face] + 1)",value:$session.decision.degrees[face],in:0...127).font(.caption)
                            }
                        }.padding(6).background(Color.white.opacity(0.04)).cornerRadius(6)
                    }
                }
                Text("rest releases; sustain holds without retriggering. Decisions are prepared one step ahead so sustain can bridge the gate. Pitch actions use the track’s allowed pool; mapped degrees beyond it clamp to its highest note. Chord tracks honor rest/sustain and keep their voicing for other actions.")
                    .font(.caption).foregroundColor(.secondary)
            }.padding(.top,10)
        } label: { Text("note chance · coin → die → musical action").font(.headline.monospaced()) }
            .padding(12).glassPanel()
            .disabled(session.fault)
    }
}
