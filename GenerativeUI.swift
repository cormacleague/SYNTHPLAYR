import SwiftUI
private typealias LocalState<Value> = SwiftUI.State<Value>

struct SoundNoisePanel: View {
    @LocalState private var expanded = true
    @ObservedObject var session: Session
    private let roots = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { expanded.toggle() } label: {
                    Label("sound & noise", systemImage: expanded ? "chevron.down" : "chevron.right")
                        .font(.headline.monospaced())
                }.buttonStyle(.plain)
                    .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                Spacer()
                Menu("demos") {
                    ForEach(HarmonyDemo.allCases, id: \.self) { demo in
                        Button(demo.rawValue) { session.addDemo(demo) }
                    }
                }.disabled(session.running || session.fault || session.tracks.count > Session.maximumTracks - 3)
                AddInstrumentButtons(session: session)
            }
            if expanded {
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading) {
                    Text("sound").font(.caption.bold())
                    Picker("Key", selection: $session.root) {
                        ForEach(roots.indices, id: \.self) { Text(roots[$0]).tag($0) }
                    }
                    Picker("Scale", selection: $session.scale) {
                        ForEach(Scale.allCases) { Text($0.label).tag($0) }
                    }
                    Text("Pitch range and motifs live on each synth. Phase8 uses its eight slots.")
                        .font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity).disabled(session.fault)
                VStack {
                    Text("order ↔ chaos   \(Int(session.chaos * 100))%")
                        .font(.caption.monospaced())
                    Slider(value: $session.chaos, in: 0...1).accessibilityLabel("Global randomness")
                    Text("Repeating motif → evolving choices\nStays in scale unless Outside notes is raised.")
                        .font(.caption).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("noise").font(.caption.bold())
                        Picker("Roll", selection: $session.rollScope) {
                            ForEach(["Pitch", "Rhythm", "Vibes", "All"], id: \.self) { Text($0) }
                        }.frame(width: 160)
                    }
                    HStack {
                        DiceSelector(sides: $session.diceSides)
                        Button("⚄ Roll") { session.roll(wheel: false) }
                        Button("Spin") { session.roll(wheel: true) }
                        WheelView(weights: session.tracks.first(where: { !$0.locked && !$0.noise.frozen })?.noise.weights ?? Array(repeating: 1, count: 8),
                                  result: session.wheelResult, turns: session.wheelTurns)
                    }
                    Text(session.rollResult).font(.caption).foregroundColor(.mint)
                    HStack {
                        Toggle("Spin on hit", isOn: $session.rollOnHit)
                        Picker("Source", selection: $session.rollSource) {
                            Text("Choose synth").tag(Optional<UUID>.none)
                            ForEach(Array(session.tracks.enumerated()), id: \.element.id) { i, track in
                                Text("\(i + 1) · \(track.displayName)").tag(Optional(track.id))
                            }
                        }
                    }
                    Text("Locks / Freeze protect rolls. Vibes nudges only controls you have set.")
                        .font(.caption2).foregroundColor(.secondary)
                }.frame(maxWidth: .infinity)
            }
            }
        }.padding(16).glassPanel()
            .disabled(session.fault)
    }
}

struct WheelView: View {
    let weights: [Double]
    let result: Int
    let turns: Double
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 2
            let weights = weights.reduce(0, +) > 0 ? weights : Array(repeating: 1.0, count: 8)
            let total = weights.reduce(0, +)
            var start = -90.0
            for index in weights.indices {
                let end = start + weights[index] / total * 360
                var path = Path()
                path.move(to: center)
                path.addArc(center: center, radius: radius, startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
                path.closeSubpath()
                context.fill(path, with: .color(Color(hue: Double(index) / 8, saturation: 0.7, brightness: index == result ? 1 : 0.5)))
                let angle = (start + end) / 2 * .pi / 180
                context.draw(Text("\(index + 1)").font(.system(size: 8)).foregroundColor(.white),
                             at: CGPoint(x: center.x + cos(angle) * radius * 0.67, y: center.y + sin(angle) * radius * 0.67))
                start = end
            }
        }.frame(width: 64, height: 64)
            .rotationEffect(.degrees(turns))
            .animation(.easeOut(duration: 0.7), value: turns)
            .accessibilityLabel("Weighted wheel. Selected degree or slot \(result + 1)")
    }
}

struct NoiseEditor: View {
    @Binding var track: Track
    let fault: Bool
    @LocalState private var expanded = false
    var body: some View {
        DisclosureGroup("noise · \(track.noise.kind.rawValue) · motif & probabilities", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Picker("Pitch generator", selection: $track.noise.kind) {
                        ForEach(ChanceKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Freeze motif", isOn: $track.noise.frozen)
                }
                HStack {
                    amount("Pitch", $track.noise.pitch)
                    amount("Rhythm", $track.noise.rhythm)
                    amount("Velocity", $track.noise.velocity)
                }
                HStack {
                    amount("Vibes roll", $track.noise.vibes)
                    amount("Spread", $track.noise.spread)
                    amount("Center", $track.noise.center)
                }
                amount("Outside notes", $track.noise.outside).disabled(track.profile == .phase8)
                Text("8-step motif · degree indices wrap within the available scale notes / Phase8 slots")
                    .font(.caption).foregroundColor(.secondary)
                HStack(spacing: 4) {
                    ForEach(0..<8) { index in
                        Stepper("\(track.noise.motif[index] + 1)", value: $track.noise.motif[index], in: 0...15)
                    }
                }
                Text("Weights · repeating degree/slot palette (also used by Spin)").font(.caption)
                HStack(spacing: 6) {
                    ForEach(0..<8) { index in
                        VStack {
                            Text("\(index + 1)").font(.caption)
                            Slider(value: $track.noise.weights[index], in: 0...10, step: 1)
                                .accessibilityLabel("Weight \(index + 1)")
                            Text("\(Int(track.noise.weights[index]))").font(.caption2)
                        }
                    }
                }
                Text("Freeze repeats the motif and rhythmic decisions. Waves remain independent. Center shapes Bell curve; Spread shapes Bell, Walk and Markov.")
                    .font(.caption2).foregroundColor(.secondary)
            }.padding(.top, 8)
        }.disabled(fault)
    }
    private func amount(_ label: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(label) \(Int(value.wrappedValue * 100))%").font(.caption)
            Slider(value: value, in: 0...1).accessibilityLabel(label)
        }
    }
}

struct MotionPanel: View {
    @ObservedObject var session: Session
    @LocalState private var expanded = true
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                if !session.motions.isEmpty {
                    LiveWaveGraph(session: session, display: session.display)
                }
                ForEach($session.motions) { $wave in
                    let index = session.motions.firstIndex(where: { $0.id == wave.id }) ?? 0
                    Text("wave \(index + 1)").font(.caption.monospaced())
                        .foregroundColor(Color(hue: Double(index) / 8, saturation: 0.65, brightness: 1))
                    Toggle("Follow Blur weather", isOn: Binding(get: { wave.followsBlur ?? false }, set: { wave.followsBlur = $0 }))
                    WaveEditor(wave: $wave, tracks: session.tracks, running: session.running,
                               value: session.motionValues[wave.id], remove: { session.motions.removeAll { $0.id == wave.id } })
                }
                Button("＋ Wave", action: session.addMotion)
                    .disabled(session.running || session.motions.count >= 8)
                Text("Waves run with Play and stop with Stop/Panic. Multiple destinations share one wave; invert a destination for opposite motion. Later waves win when musical targets overlap. Hardware retains its last sent value.")
                    .font(.caption).foregroundColor(.secondary)
            }.padding(.top, 10)
        } label: {
            Text("waves · \(session.motions.count) modulators").font(.headline.monospaced())
        }.padding(16).glassPanel()
            .disabled(session.fault)
    }
}

struct WaveGraph: View {
    let waves: [MotionWave]
    let elapsed: Double
    let bpm: Double
    let values: [UUID: Double]
    let runtime: [UUID: MotionRuntime]
    var body: some View {
        Canvas { context, size in
            for line in 0...4 {
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: size.height * Double(line) / 4))
                grid.addLine(to: CGPoint(x: size.width, y: size.height * Double(line) / 4))
                context.stroke(grid, with: .color(.white.opacity(0.1)))
            }
            for (index, wave) in waves.enumerated() where wave.enabled {
                let color = Color(hue: Double(index) / 8, saturation: 0.65, brightness: 1)
                var path = Path()
                let reset = runtime[wave.id]?.resetAt ?? 0
                for point in 0...240 {
                    let x = Double(point) / 240
                    let time = max(0, elapsed - reset) + (x - 0.25) * 8 * 60 / bpm
                    let value = wave.raw(cycle: wave.cycle(seconds: max(0, time), bpm: bpm))
                    let location = CGPoint(x: x * size.width, y: (1 - value) * (size.height - 10) + 5)
                    if point == 0 { path.move(to: location) } else { path.addLine(to: location) }
                }
                context.stroke(path, with: .color(color), lineWidth: 2)
                let actual = values[wave.id] ?? wave.raw(cycle: 0)
                context.fill(Path(ellipseIn: CGRect(x: size.width * 0.25 - 4, y: (1 - actual) * (size.height - 10) + 1, width: 8, height: 8)), with: .color(color))
            }
            var cursor = Path()
            cursor.move(to: CGPoint(x: size.width * 0.25, y: 0))
            cursor.addLine(to: CGPoint(x: size.width * 0.25, y: size.height))
            context.stroke(cursor, with: .color(.white.opacity(0.6)), style: StrokeStyle(dash: [3, 3]))
        }.frame(height: 120).background(Color.black.opacity(0.3)).clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topLeading) {
                Text(waves.isEmpty ? "Add a wave to animate rhythm, pitch or Vibes." : "8 beats · curves = shape · dots = smoothed output")
                    .font(.caption2).padding(5)
            }.accessibilityLabel("Live modulation wave diagram")
    }
}

struct WaveEditor: View {
    @Binding var wave: MotionWave
    let tracks: [Track]
    let running: Bool
    let value: Double?
    let remove: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Toggle("Active", isOn: $wave.enabled)
                Picker("Shape", selection: $wave.shape) {
                    ForEach(MotionShape.allCases) { Text($0.rawValue).tag($0) }
                }.frame(width: 220)
                Toggle("Tempo sync", isOn: $wave.sync)
                if wave.sync {
                    Picker("Cycle", selection: $wave.beats) {
                        ForEach([0.25, 0.5, 1, 2, 4, 8, 16, 32, 64], id: \.self) { Text("\($0, specifier: "%g") beats").tag($0) }
                    }.frame(width: 165)
                } else {
                    Text("\(wave.hz, specifier: "%.2f") Hz").font(.caption.monospaced())
                    Slider(value: $wave.hz, in: 0.01...4).accessibilityLabel("Wave frequency")
                }
                Text(value.map { "\(Int($0 * 100))%" } ?? "Ready").font(.caption.monospaced()).frame(width: 50)
                Button("−", action: remove).disabled(running).accessibilityLabel("Remove wave")
            }
            HStack {
                control("Phase", $wave.phase)
                control("Slope / duty", $wave.slope)
                control("Smoothing", $wave.smoothing)
                Picker("Restart on hit", selection: $wave.trigger) {
                    Text("Free running").tag(Optional<UUID>.none)
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { i, track in
                        Text("\(i + 1) · \(track.displayName)").tag(Optional(track.id))
                    }
                }.frame(width: 265)
            }
            ForEach($wave.targets) { $target in
                MotionTargetEditor(target: $target, tracks: tracks, running: running,
                                   remove: { wave.targets.removeAll { $0.id == target.id } })
            }
            Button("＋ Destination") {
                if let track = tracks.first { wave.targets.append(MotionTarget(trackID: track.id)) }
            }.disabled(running || tracks.isEmpty || wave.targets.count >= 4)
        }.padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.04)))
    }
    private func control(_ title: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading) {
            Text("\(title) \(Int(value.wrappedValue * 100))%").font(.caption)
            Slider(value: value, in: 0...1).accessibilityLabel(title)
        }
    }
}

struct MotionTargetEditor: View {
    @Binding var target: MotionTarget
    let tracks: [Track]
    let running: Bool
    let remove: () -> Void
    var track: Track? { tracks.first { $0.id == target.trackID } }
    var body: some View {
        HStack(spacing: 10) {
            Toggle("armed", isOn: $target.enabled).labelsHidden().help("arm or pause this destination")
            Picker("Synth", selection: Binding(get: { target.trackID }, set: { id in
                target.trackID = id
                if let track = tracks.first(where: { $0.id == id }) {
                    target.profile = track.profile
                    target.cc = track.profile.vibeParameters.first?.cc ?? 0
                }
            })) {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { i, track in
                    Text("\(i + 1) · \(track.displayName)").tag(track.id)
                }
            }.frame(width: 180).disabled(running)
            Picker("Target", selection: Binding(get: { target.kind }, set: { kind in
                target.kind = kind
                if let track { target.profile = track.profile; target.cc = track.profile.vibeParameters.first?.cc ?? 0 }
            })) {
                ForEach(MotionTargetKind.allCases) { Text($0.rawValue).tag($0) }
            }.frame(width: 170).disabled(running)
            if target.kind == .vibe, let track {
                Picker("CC", selection: Binding(get: { target.cc }, set: { target.cc = $0; target.profile = track.profile })) {
                    ForEach(track.profile.vibeParameters.filter { $0.choices.isEmpty }) { Text($0.label).tag($0.cc) }
                }.frame(width: 150).disabled(running)
                if track.usesPreview || track.profile != target.profile { Text("Hardware / reselect CC").font(.caption2).foregroundColor(.orange) }
            }
            range("Min", $target.minimum)
            range("Max", $target.maximum)
            range("Depth", $target.depth)
            Toggle("Invert", isOn: $target.inverted)
            Button("−", action: remove).disabled(running).accessibilityLabel("Remove destination")
        }.font(.caption)
    }
    private func range(_ label: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(label) \(Int(value.wrappedValue * 100))%")
            Slider(value: value, in: 0...1).accessibilityLabel(label)
        }.frame(minWidth: 60)
    }
}

struct InternalPanel: View {
    @Binding var track: Track
    let running: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("internal · sound & noise").font(.headline.monospaced())
            Picker("Instrument", selection: $track.internalSettings.sound) {
                ForEach(InternalSound.allCases) { Text($0.rawValue).tag($0) }
            }
            if track.internalSettings.sound != .profile {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    knob("Brightness", $track.internalSettings.tone)
                    knob("Level", $track.internalSettings.level)
                    knob("Attack", $track.internalSettings.attack)
                    knob("Decay", $track.internalSettings.decay)
                    knob("Release", $track.internalSettings.release)
                    knob("Noise mix", $track.internalSettings.noiseMix)
                    if [.chipLead,.velvetPulse].contains(track.internalSettings.sound) { knob("Pulse width", $track.internalSettings.duty) }
                }
                Text(track.internalSettings.sound.percussion
                     ? "One-shot percussion. Attack is fixed; Decay shapes the hit. Noise mix adds texture. Use separate tracks for overlapping drums."
                     : "Tone and envelope update during playback. Noise mix affects noise instruments. Add Waves for movement.")
                    .font(.caption).foregroundColor(.secondary)
            } else {
                Text("Choose an internal instrument for editable sound controls.").font(.caption)
            }
        }.padding(14).frame(width: 290)
            .glassPanel()
    }
    private func knob(_ label: String, _ value: Binding<Double>) -> some View {
        Knob(label: label, value: value, range: 0...1, defaultValue: 0.5, accent: .mint)
    }
}

struct LiveWaveGraph: View {
    let session: Session
    @ObservedObject var display: PlaybackDisplay
    var body: some View {
        WaveGraph(waves: session.motions, elapsed: display.seconds, bpm: session.bpm,
                  values: display.waveValues, runtime: session.motionRuntime)
    }
}

struct TurnsPanel: View {
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay
    @LocalState private var expanded = false
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("master ring", selection: $session.masterTrack) {
                    Text("first enabled synth").tag(Optional<UUID>.none)
                    ForEach(Array(session.tracks.enumerated()), id: \.element.id) { index, track in
                        Text("\(index + 1) · \(track.displayName)").tag(Optional(track.id))
                    }
                }.frame(width: 330)
                ForEach($session.turnEvents) { $event in
                    HStack {
                        Toggle("active", isOn: $event.enabled).labelsHidden()
                        Stepper("every \(event.every)", value: $event.every, in: 1...128).frame(width: 120)
                        Stepper("offset \(event.offset)", value: $event.offset, in: 0...127).frame(width: 125)
                        Picker("action", selection: $event.action) {
                            ForEach(TurnAction.allCases) { Text($0.rawValue).tag($0) }
                        }.frame(width: 185)
                        if event.action.isDice { DiceSelector(sides: $event.diceSides) }
                        if [.rotate, .motif, .density, .musicalDice].contains(event.action) || event.action.mixTarget != nil {
                            Picker("target", selection: $event.target) {
                                Text("all unlocked").tag(Optional<UUID>.none)
                                ForEach(Array(session.tracks.enumerated()), id: \.element.id) { index, track in
                                    Text("\(index + 1) · \(track.displayName)").tag(Optional(track.id))
                                }
                            }.frame(width: 200)
                        } else if event.action == .scale {
                            Picker("scale", selection: $event.scale) {
                                ForEach(Scale.allCases) { Text($0.label).tag($0) }
                            }.frame(width: 200)
                        }
                        if [.density, .chaos, .wavePhase].contains(event.action) || event.action.mixTarget != nil {
                            VStack { Text("value \(Int(event.amount * 100))%"); Slider(value: $event.amount, in: 0...1) }.frame(width: 110)
                        }
                        VStack { Text("chance \(Int(event.probability * 100))%"); Slider(value: $event.probability, in: 0...1) }.frame(width: 110)
                        Button("−") { session.turnEvents.removeAll { $0.id == event.id } }.accessibilityLabel("remove turn event")
                    }.font(.caption)
                    if event.action == .rollScale {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                            ForEach(0..<event.diceSides, id: \.self) { face in
                                Picker("face \(face + 1)", selection: $event.dieScales[face]) {
                                    ForEach(Scale.allCases) { Text($0.label).tag($0) }
                                }.font(.caption)
                            }
                        }.padding(.bottom, 8)
                    }
                }
                Button("＋ turn event") { session.turnEvents.append(TurnEvent()) }.disabled(session.turnEvents.count >= 32)
                Text("one turn = one master-ring rotation · events run top to bottom; later conflicting values win · changes affect upcoming notes")
                    .font(.caption).foregroundColor(.secondary)
                Text(session.turnMessage).font(.caption).foregroundColor(.mint)
            }.padding(.top, 10)
        } label: {
            Text("turns · \(display.turns) completed · \(session.turnEvents.count) events").font(.headline.monospaced())
        }.padding(12).glassPanel()
            .disabled(session.fault)
    }
}

struct DiceSelector: View {
    @Binding var sides: Int
    @LocalState private var open = false
    private let choices = [4, 6, 8, 10, 12, 20]
    var body: some View {
        HStack(spacing: 4) {
            Button { open.toggle() } label: {
                HStack(spacing: 4) {
                    DiceIcon(sides: sides).frame(width: 35, height: 35)
                    Text("d\(sides)").font(.caption.monospaced())
                }
            }.buttonStyle(.plain)
                .accessibilityLabel("choose die, d\(sides)")
                .popover(isPresented: $open) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("choose a die").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(80)), count: 3), spacing: 12) {
                            ForEach(choices, id: \.self) { value in
                                Button { sides = value; open = false } label: {
                                    VStack {
                                        DiceIcon(sides: value).frame(width: 48, height: 48)
                                        Text("d\(value)")
                                    }.padding(8).background(RoundedRectangle(cornerRadius: 8).fill(value == sides ? Color.teal.opacity(0.3) : Color.black.opacity(0.2)))
                                }.buttonStyle(.plain).accessibilityLabel("select d\(value)")
                            }
                        }
                    }.padding(16)
                }
            VStack(spacing: 0) {
                Button { shift(1) } label: { Image(systemName: "chevron.up") }
                    .accessibilityLabel("next die")
                Button { shift(-1) } label: { Image(systemName: "chevron.down") }
                    .accessibilityLabel("previous die")
            }.buttonStyle(.borderless).font(.system(size: 9))
        }
    }
    private func shift(_ delta: Int) {
        let index = choices.firstIndex(of: sides) ?? 1
        sides = choices[(index + delta + choices.count) % choices.count]
    }
}

struct DiceIcon: View {
    let sides: Int
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * w, y: y * h) }
            let outline: [CGPoint]
            let facets: [[CGPoint]]
            switch sides {
            case 4:
                outline = [p(0.5,0.06),p(0.06,0.88),p(0.94,0.88)]
                facets = [[p(0.5,0.06),p(0.5,0.6),p(0.06,0.88)],[p(0.5,0.6),p(0.94,0.88)]]
            case 6:
                outline = [p(0.5,0.05),p(0.91,0.26),p(0.91,0.73),p(0.5,0.95),p(0.09,0.73),p(0.09,0.26)]
                facets = [[p(0.09,0.26),p(0.5,0.49),p(0.91,0.26)],[p(0.5,0.49),p(0.5,0.95)]]
            case 8, 10:
                outline = [p(0.5,0.04),p(0.95,0.5),p(0.5,0.96),p(0.05,0.5)]
                facets = sides == 8
                    ? [[p(0.5,0.04),p(0.5,0.36),p(0.05,0.5)],[p(0.5,0.36),p(0.95,0.5)],[p(0.5,0.36),p(0.5,0.96)]]
                    : [[p(0.5,0.04),p(0.5,0.25),p(0.05,0.5),p(0.5,0.78),p(0.95,0.5),p(0.5,0.25)],[p(0.5,0.78),p(0.5,0.96)]]
            case 12:
                outline = [p(0.3,0.06),p(0.7,0.06),p(0.96,0.36),p(0.84,0.8),p(0.5,0.98),p(0.16,0.8),p(0.04,0.36)]
                facets = [[p(0.3,0.06),p(0.32,0.33),p(0.68,0.33),p(0.7,0.06)],
                          [p(0.32,0.33),p(0.23,0.65),p(0.5,0.85),p(0.77,0.65),p(0.68,0.33)],
                          [p(0.23,0.65),p(0.16,0.8)],[p(0.77,0.65),p(0.84,0.8)]]
            default:
                outline = [p(0.5,0.04),p(0.85,0.18),p(0.98,0.53),p(0.8,0.86),p(0.5,0.98),p(0.2,0.86),p(0.02,0.53),p(0.15,0.18)]
                facets = [[p(0.15,0.18),p(0.5,0.34),p(0.85,0.18)],
                          [p(0.5,0.04),p(0.5,0.34),p(0.25,0.65),p(0.75,0.65),p(0.5,0.34)],
                          [p(0.02,0.53),p(0.25,0.65),p(0.2,0.86)],
                          [p(0.98,0.53),p(0.75,0.65),p(0.8,0.86)],
                          [p(0.25,0.65),p(0.5,0.98),p(0.75,0.65)]]
            }
            var shape = Path(); shape.addLines(outline); shape.closeSubpath()
            context.fill(shape, with: .linearGradient(Gradient(colors: [.teal.opacity(0.25), .indigo.opacity(0.65)]), startPoint: .zero, endPoint: p(1,1)))
            context.stroke(shape, with: .color(.white.opacity(0.75)), lineWidth: 1.5)
            for points in facets {
                var facet = Path(); facet.addLines(points)
                context.stroke(facet, with: .color(.white.opacity(0.5)), lineWidth: 1)
            }
            context.draw(Text("\(sides)").font(.system(size: min(w,h) * 0.25, weight: .bold)).foregroundColor(.white), at: p(0.5,0.57))
        }.accessibilityHidden(true)
    }
}
