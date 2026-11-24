import SwiftUI
private typealias ModuleState<Value> = SwiftUI.State<Value>


struct ModulesView: View {
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Menu {
                        ForEach(ModuleKind.allCases) { kind in
                            Button(kind.rawValue) { session.addModule(kind) }
                        }
                    } label: {
                        Label("Add Module", systemImage: "plus")
                    }
                    .fixedSize()
                    .disabled(session.modules.count >= 16)
                    Text("\(session.modules.count) modules").foregroundStyle(.secondary)
                    Spacer()
                    Picker("Key", selection: $session.root) {
                        ForEach(Array(["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"].enumerated()), id: \.offset) {
                            Text($0.element).tag($0.offset)
                        }
                    }.fixedSize()
                    Picker("Scale", selection: $session.scale) {
                        ForEach(Scale.allCases) { Text($0.label).tag($0) }
                    }.fixedSize()
                }
                if session.modules.isEmpty {
                    HStack(spacing: 16) {
                        ForEach([ModuleKind.rhythm, .chords, .ambient]) { kind in
                            Button { session.addModule(kind) } label: {
                                VStack(alignment: .leading, spacing: 16) {
                                    Image(systemName: kind.symbol).font(.system(size: 42, weight: .light))
                                        .foregroundStyle(kind.color)
                                    Text(kind.rawValue).font(.title3.bold())
                                }
                                .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
                                .padding(20)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 17))
                            }.buttonStyle(.plain)
                        }
                    }
                }
                ForEach($session.modules) { $module in
                    let id = module.id
                    ModuleCard(module: $module, session: session, display: display,
                               canMoveUp: session.modules.first?.id != id,
                               canMoveDown: session.modules.last?.id != id)
                }
            }.padding(5)
        }
        .disabled(session.fault)
    }
}

private extension ModuleKind {
    var color: Color {
        switch self {
        case .rhythm: Color(red: 1, green: 0.53, blue: 0.26)
        case .chords: Color(red: 0.68, green: 0.57, blue: 1)
        case .ambient: Color(red: 0.31, green: 0.88, blue: 0.78)
        case .acid: Color(red: 0.78, green: 0.9, blue: 0.34)
        case .melody: Color(red: 1, green: 0.53, blue: 0.76)
        case .response: Color(red: 0.46, green: 0.76, blue: 1)
        }
    }

    var symbol: String {
        switch self {
        case .rhythm: "circle.dotted.circle"
        case .chords: "point.3.connected.trianglepath.dotted"
        case .ambient: "waveform.path"
        case .acid: "bolt.horizontal"
        case .melody: "music.note"
        case .response: "arrow.left.arrow.right"
        }
    }
}

private struct ModuleCard: View {
    @Binding var module: InstrumentModule
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay
    let canMoveUp: Bool
    let canMoveDown: Bool
    @ModuleState private var advanced = false
    @ModuleState private var routing = false
    @ModuleState private var rotationAtDragStart: Int?
    @ModuleState private var selectedLane = 0
    private let laneNames = ["Inner", "Middle", "Outer"]
    private var lane: RhythmLane {
        get { module.lanes[selectedLane] }
        nonmutating set { module.lanes[selectedLane] = newValue }
    }

    private var color: Color { module.kind.color }
    private var routes: [Route] { module.outputs.compactMap { session.moduleRoutes[$0.id] } }
    private var position: Int? { routes.compactMap { display.positions[$0] }.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Label(module.kind.rawValue, systemImage: module.kind.symbol)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                if routes.contains(where: { display.pendingModules.contains($0) }) {
                    Label("Next cycle", systemImage: "clock").font(.caption).foregroundStyle(.secondary)
                        .help("Pattern changes are queued for the next cycle boundary.")
                }
                Spacer()
                Toggle("Mute", isOn: $module.muted).toggleStyle(.button)
                Toggle("Solo", isOn: $module.solo).toggleStyle(.button)
                Menu {
                    Button("Move Up") { session.moveModule(module.id, by: -1) }.disabled(!canMoveUp)
                    Button("Move Down") { session.moveModule(module.id, by: 1) }.disabled(!canMoveDown)
                    Button("Duplicate") { session.duplicateModule(module.id) }.disabled(session.modules.count >= 16)
                    Button("Remove", role: .destructive) {
                        let id = module.id
                        session.modules.removeAll { $0.id == id }
                    }
                } label: { Label("Module actions", systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
                .fixedSize()
            }
            HStack(alignment: .center, spacing: 22) {
                graphic
                    .frame(height: 205)
                    .frame(maxWidth: .infinity)
                    .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(color.opacity(0.28)) }
                VStack(alignment: .leading, spacing: 12) {
                    simpleControls
                    HStack {
                        randomButton(.dice, "dice", "Roll one unlocked decision")
                        randomButton(.mutate, "wand.and.stars", "Nudge one unlocked setting")
                        randomButton(.regenerate, "arrow.triangle.2.circlepath", "Rebuild unlocked settings")
                    }
                    DisclosureGroup("Advanced", isExpanded: $advanced) { advancedControls.padding(.top, 10) }
                }.frame(width: 325)
            }
            DisclosureGroup(isExpanded: $routing) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach($module.outputs) { $output in
                        outputRow($output)
                    }
                    HStack {
                        Button("Add Software Output") { module.outputs.append(ModuleOutput(sound: module.kind.sound)) }
                        Button("Add MIDI Output") {
                            module.outputs.append(ModuleOutput(software: false, sound: module.kind.sound))
                        }
                    }.disabled(module.outputs.count >= 16)
                }.padding(.top, 10)
            } label: {
                Label("Outputs · \(module.outputs.count)", systemImage: reportsIssue ? "exclamationmark.circle" : "point.3.filled.connected.trianglepath.dotted")
            }
        }
        .padding(15)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 17))
        .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(color.opacity(0.35)) }
        .tint(color)
    }

    private var reportsIssue: Bool {
        module.outputs.contains { output in
            session.moduleIssues[output.id] != nil ||
                (!output.software && output.hardwareEndpoint(in: session.outputs) == nil)
        }
    }

    private func randomButton(_ action: ModuleChange, _ image: String, _ help: String) -> some View {
        Button {
            var random = SystemRandomNumberGenerator()
            module.randomize(action, lane: selectedLane, using: &random)
        } label: {
            Label(action.rawValue, systemImage: image)
        }.help(help)
    }

    @ViewBuilder private var simpleControls: some View {
        switch module.kind {
        case .rhythm:
            Picker("Ring", selection: $selectedLane) {
                ForEach(laneNames.indices, id: \.self) { Text(laneNames[$0]).tag($0) }
            }.pickerStyle(.segmented)
            Stepper("Pulses · \(lane.ring.hits)", value: Binding(get: { lane.ring.hits }, set: { lane.ring.hits = $0 }), in: 0...lane.ring.steps)
            Stepper("Rotation · \(lane.ring.rotation)", value: Binding(get: { lane.ring.rotation }, set: { lane.rotate(to: $0) }),
                    in: 0...(lane.ring.steps - 1))
        case .chords, .ambient:
            Picker(module.kind == .ambient ? "Beats per wave" : "Beats per chord", selection: $module.pace) {
                ForEach([1, 2, 4, 8, 16], id: \.self) { Text(String($0)).tag(Double($0)) }
            }.pickerStyle(.segmented)
            Stepper("Voices · \(module.voiceCount)", value: $module.voiceCount, in: 1...4)
        case .acid, .melody, .response:
            Slider(value: $module.articulation, in: 0.05...0.95) {
                Text(module.kind == .acid ? "Slide probability" : "Ornaments")
            }
            Slider(value: $module.variation) { Text("Variation") }
        }
    }

    private var advancedControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            if module.kind == .rhythm {
                Stepper("Steps · \(lane.ring.steps)", value: Binding(get: { lane.ring.steps }, set: {
                    lane.resize(to: $0, preservingHits: false, preservingRotation: false)
                }), in: 2...32)
                Stepper("MIDI note · \(lane.note)", value: Binding(get: { lane.note }, set: { lane.note = $0 }), in: 24...96)
                Picker("Subdivision", selection: $module.pace) {
                    Text("Quarter").tag(1.0); Text("Eighth").tag(0.5); Text("Sixteenth").tag(0.25)
                }
                Button("Clear manual steps") { lane.overrides = [:] }.disabled(lane.overrides.isEmpty)
            } else {
                Stepper("Register · \(module.register) semitones", value: $module.register, in: -12...12)
            }
            if module.kind.dance == .modalDance {
                Picker("Phrase style", selection: $module.style) {
                    ForEach(Array(DanceStyle.allCases.enumerated()), id: \.offset) { Text($0.element.rawValue).tag($0.offset) }
                }
            }
            if module.kind.dance == .off {
                Slider(value: $module.articulation, in: 0.05...0.95) {
                    Text(module.kind == .ambient ? "Sustain and common tones" : "Gate")
                }
            }
            Menu("Parameter Locks") {
                ForEach(module.parameters) { parameter in
                    Toggle(parameter.rawValue, isOn: Binding(get: { module.locks.contains(parameter) }, set: {
                        if $0 { module.locks.insert(parameter) } else { module.locks.remove(parameter) }
                    }))
                }
            }.help("Protect settings from Dice, Mutate and Regenerate")
        }
    }

    private func outputRow(_ binding: Binding<ModuleOutput>) -> some View {
        let output = binding.wrappedValue
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                if output.software {
                    Picker("Software", selection: binding.sound) {
                        ForEach(InternalSound.allCases) { Text($0.rawValue).tag($0) }
                    }.frame(maxWidth: 265)
                } else {
                    let endpoint = Binding(get: { output.hardwareEndpoint(in: session.outputs) ?? 0 }, set: { value in
                        binding.endpoint.wrappedValue = value
                        binding.uniqueID.wrappedValue = session.outputs.first { $0.id == value }?.uniqueID
                    })
                    Picker("MIDI", selection: endpoint) {
                        Text("Select output").tag(UInt32(0))
                        ForEach(session.outputs) { Text($0.name).tag($0.id) }
                    }.frame(maxWidth: 260)
                    Picker("Profile", selection: binding.profile) {
                        Text("Generic polyphonic").tag(Profile.software)
                        ForEach(Profile.allCases.filter { $0 != .software }) { Text($0.rawValue).tag($0) }
                    }.fixedSize()
                    Stepper("Ch \(output.channel)", value: binding.channel, in: 1...16).fixedSize()
                }
                if module.kind == .rhythm {
                    Picker("Ring", selection: binding.lane) {
                        ForEach(laneNames.indices, id: \.self) { Text(laneNames[$0]).tag($0) }
                    }.fixedSize()
                }
                if module.kind.harmonic {
                    Picker("Voice", selection: binding.voice) {
                        Text("All").tag(0)
                        ForEach(1...4, id: \.self) { Text(String($0)).tag($0) }
                    }.fixedSize()
                }
                if module.kind == .response {
                    Picker("Part", selection: binding.answer) {
                        Text("Call").tag(false); Text("Response").tag(true)
                    }.fixedSize()
                }
                if !output.software && module.kind.dance != .off && output.profile != .phase8 {
                    Toggle("Pitch bend", isOn: binding.bendReady).fixedSize()
                        .help("Enable only if the receiving instrument is set to a ±2 semitone bend range.")
                }
                Spacer(minLength: 4)
                Button {
                    module.outputs.removeAll { $0.id == output.id }
                } label: {
                    Label("Remove output", systemImage: "minus.circle").labelStyle(.iconOnly)
                }
            }
            if let issue = session.moduleIssues[output.id] {
                Text(issue).font(.caption).foregroundStyle(.orange)
            } else if !output.software && output.profile == .matriarch && module.kind.harmonic && output.voice == 0 {
                Text("Set Matriarch to 4-note paraphony on this MIDI channel.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var graphic: some View {
        switch module.kind {
        case .rhythm: ringGraphic
        case .chords: harmonyGraphic(ambient: false)
        case .ambient: harmonyGraphic(ambient: true)
        default: phraseGraphic
        }
    }

    private var ringGraphic: some View {
        GeometryReader { bounds in
            let center = CGPoint(x: bounds.size.width / 2, y: bounds.size.height / 2)
            let mask = lane.mask
            ZStack {
                ForEach(module.lanes.indices, id: \.self) { index in
                    ringLane(index, center: center, radius: Double(44 + 22 * index))
                }
                VStack(spacing: 3) {
                    Image(systemName: "rotate.right")
                    Text("\(mask.filter { $0 }.count) / \(mask.count)").monospacedDigit()
                }
                .font(.caption.weight(.semibold)).foregroundStyle(color)
                .frame(width: 56, height: 53)
                .background(.white.opacity(0.06), in: Circle())
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 5).onChanged { drag in
                    let start = rotationAtDragStart ?? lane.ring.rotation
                    rotationAtDragStart = start
                    let offset = Int((drag.translation.width / 12).rounded())
                    lane.rotate(to: ((start + offset) % mask.count + mask.count) % mask.count)
                }.onEnded { _ in rotationAtDragStart = nil })
                .position(center)
                .accessibilityLabel("Drag horizontally to rotate the ring")
            }
        }
    }

    private func ringLane(_ laneIndex: Int, center: CGPoint, radius: Double) -> some View {
        let rhythm = module.lanes[laneIndex]
        let mask = rhythm.mask
        let currentStep = module.outputs.filter { $0.lane == laneIndex }
            .compactMap { session.moduleRoutes[$0.id] }
            .compactMap { display.positions[$0] }.first
        let selected = selectedLane == laneIndex
        return ZStack {
            Circle().stroke(color.opacity(selected ? 0.55 : 0.23), lineWidth: 1)
                .frame(width: radius * 2, height: radius * 2).position(center)
            ForEach(mask.indices, id: \.self) { index in
                let theta = Double(index) / Double(mask.count) * .pi * 2 - .pi / 2
                let on = mask[index]
                let current = currentStep == index
                Button {
                    selectedLane = laneIndex
                    let value = !on
                    module.lanes[laneIndex].overrides[index] = value == rhythm.ring.contains(index) ? nil : value
                } label: {
                    Circle().fill(on ? color.opacity(selected ? 1 : 0.73) : .white.opacity(0.22))
                        .frame(width: on ? 9 : 5)
                        .shadow(color: on ? color.opacity(0.8) : .clear, radius: current ? 9 : 3)
                        .frame(width: 15, height: 15)
                        .background(current ? .white.opacity(0.33) : .clear, in: Circle())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(laneNames[laneIndex]) ring, step \(index + 1), \(on ? "on" : "off")")
                .position(x: center.x + cos(theta) * radius, y: center.y + sin(theta) * radius)
            }
        }
    }

    private func harmonyGraphic(ambient: Bool) -> some View {
        let key = ModuleScoreKey(degrees: module.degrees, inversions: module.inversions, register: module.register,
                                 voices: module.voiceCount, root: session.root, scale: session.scale)
        return HarmonyModuleGraphic(module: $module, scoreKey: key, color: color, ambient: ambient,
                                    position: position, routes: routes, activity: session.activity)
    }

    private var phraseGraphic: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: !session.running)) { _ in
            let style = DanceStyle.allCases[module.style]
            let rhythm = module.kind.dance.rhythm(style)
            let motif = module.kind.dance.motif(style)
            let now = ProcessInfo.processInfo.systemUptime
            let recent = routes.flatMap { session.activity.recentOnsets($0, limit: 8) }
            Canvas { context, size in
                if module.kind == .response {
                    for (index, answer) in [false, true].enumerated() {
                        let partRoutes = module.outputs.filter { $0.answer == answer }.compactMap { session.moduleRoutes[$0.id] }
                        let lit = partRoutes.map { session.activity.level($0, at: now, fade: 0.8) }.max() ?? 0
                        let x = size.width * (index == 0 ? 0.28 : 0.72)
                        let center = CGPoint(x: x, y: size.height / 2)
                        for radius in [24.0, 36.0, 51.0] {
                            let circle = CGRect(x: x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                            context.stroke(Path(ellipseIn: circle), with: .color(color.opacity(0.22 + lit * 0.7)), lineWidth: 2)
                        }
                        context.draw(Text(answer ? "RESPONSE" : "CALL").font(.caption2.monospaced()).foregroundColor(.white), at: center)
                    }
                } else {
                    var contour = Path()
                    for index in rhythm.indices {
                        let x = 22 + (size.width - 44) * Double(index) / Double(max(1, rhythm.count - 1))
                        let y = 112 - 8 * Double(motif[index % motif.count])
                        let point = CGPoint(x: x, y: y)
                        if index == 0 { contour.move(to: point) } else { contour.addLine(to: point) }
                        let weight = rhythm[index]
                        let radius = weight == 3 ? 6.0 : 3.0
                        context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                                     with: .color(color.opacity(position == index ? 1 : weight > 0 ? 0.65 : 0.23)))
                        if module.kind == .melody && weight > 0 {
                            var branch = Path(); branch.move(to: point); branch.addLine(to: CGPoint(x: x + 8, y: y - 14))
                            context.stroke(branch, with: .color(color.opacity(module.articulation * 0.8)), lineWidth: 1)
                        }
                    }
                    context.stroke(contour, with: .color(color.opacity(0.42)), lineWidth: 1.5)
                }
                for onset in recent where now - onset.time < 2 {
                    let x = size.width - 16 - (size.width - 32) * max(0, now - onset.time) / 2
                    let y = size.height - 14 - Double(pitchClass(onset.note)) * 2
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 4, height: 4)), with: .color(color))
                }
            }
            .accessibilityLabel("\(module.kind.rawValue) phrase and recent notes")
        }
    }
}

private struct HarmonyModuleGraphic: View {
    @Binding var module: InstrumentModule
    let scoreKey: ModuleScoreKey
    let color: Color
    let ambient: Bool
    let position: Int?
    let routes: [Route]
    let activity: NoteActivity
    @ModuleState private var voicings: [[Int]] = []

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: routes.isEmpty)) { timeline in
            GeometryReader { geometry in
                let sounding = Set(routes.flatMap { activity.soundingNotes($0) })
                let age = timeline.date.timeIntervalSinceReferenceDate
                ZStack {
                    Canvas { context, size in
                        for (column, notes) in voicings.enumerated() {
                            for (voice, pitch) in notes.enumerated() {
                                let point = location(column, pitch, size)
                                let lit = position == column && sounding.contains(pitch)
                                if column + 1 < voicings.count, voicings[column + 1].indices.contains(voice) {
                                    let end = location(column + 1, voicings[column + 1][voice], size)
                                    var connection = Path()
                                    connection.move(to: point)
                                    let mid = (point.x + end.x) / 2
                                    let drift = ambient && lit ? sin(age * 1.4 + Double(voice)) * 12 : 0
                                    connection.addCurve(to: end, control1: CGPoint(x: mid, y: point.y + drift),
                                                        control2: CGPoint(x: mid, y: end.y - drift))
                                    context.stroke(connection, with: .color(color.opacity(lit ? 0.88 : 0.28)),
                                                   style: StrokeStyle(lineWidth: ambient ? (lit ? 8 : 4) : 1.5, lineCap: .round))
                                }
                                let width = ambient && lit ? 12.0 : 6.0
                                context.fill(Path(ellipseIn: CGRect(x: point.x - width / 2, y: point.y - width / 2,
                                                                   width: width, height: width)),
                                             with: .color(lit ? .white : color))
                            }
                        }
                    }.accessibilityHidden(true)
                    ForEach(module.degrees.indices, id: \.self) { index in
                        Button {
                            module.degrees[index] = (module.degrees[index] + 1) % 7
                        } label: {
                            HStack(spacing: 4) {
                                Text("Degree \(module.degrees[index] + 1)")
                                if module.chordLocks.contains(index) { Image(systemName: "lock.fill") }
                            }
                            .font(.caption2.monospaced())
                            .foregroundStyle(position == index ? .white : color)
                        }
                        .buttonStyle(.borderless)
                        .help("Change chord degree. Use the context menu to invert or lock this chord.")
                        .contextMenu {
                            Button("Next Inversion") { module.inversions[index] = (module.inversions[index] + 1) % 4 }
                            Button(module.chordLocks.contains(index) ? "Unlock Chord" : "Lock Chord") {
                                if module.chordLocks.contains(index) { module.chordLocks.remove(index) }
                                else { module.chordLocks.insert(index) }
                            }
                        }
                        .position(x: location(index, 60, geometry.size).x, y: geometry.size.height - 18)
                    }
                }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: scoreKey) { _ in refresh() }
    }

    private func refresh() { voicings = module.voicings(root: scoreKey.root, scale: scoreKey.scale) }

    private func location(_ column: Int, _ pitch: Int, _ size: CGSize) -> CGPoint {
        CGPoint(x: size.width * (Double(column) + 0.5) / Double(module.degrees.count),
                y: 16 + (size.height - 49) * (1 - Double(pitch - (44 + module.register)) / 34))
    }
}
