import SwiftUI

// Select the property wrapper on toolchains that also expose a State macro.
private typealias ViewState<Value> = SwiftUI.State<Value>

/// A rotary control. Drag up or right to increase; double-click to restore the default.
struct Knob: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    let accent: Color
    var displayText: String? = nil
    @Environment(\.isEnabled) private var isEnabled
    @ViewState private var dragStart: Double?

    private let diameter: CGFloat = 54
    private let sweep = 0.75 // Fraction of a full turn the knob travels.
    private var span: Double { range.upperBound - range.lowerBound }
    private var fraction: Double { (value - range.lowerBound) / span }
    private var percent: String { "\(Int((value * 100).rounded()))%" }

    var body: some View {
        VStack(spacing: 5) {
            dial
            Text(label.lowercased()).font(Theme.labelFont).foregroundColor(Theme.engraving)
            Text(displayText ?? percent).font(Theme.labelFont.monospacedDigit()).foregroundColor(.primary)
        }
        .opacity(isEnabled ? 1 : 0.55)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(displayText ?? percent)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(value + span / 20)
            case .decrement: set(value - span / 20)
            @unknown default: break
            }
        }
    }

    private var dial: some View {
        ZStack {
            arc(to: 1).stroke(Color.white.opacity(0.14), style: arcStroke)
            arc(to: fraction).stroke(accent, style: arcStroke).shadow(color: accent.opacity(0.8), radius: 4)
            // The lighting stays fixed while only the pointer turns, like a real knob under a lamp.
            Circle()
                .fill(AngularGradient(colors: [.gray, .black, .gray, .white.opacity(0.75), .gray, .black, .gray],
                                      center: .center))
                .padding(7)
                .shadow(color: .black.opacity(0.7), radius: 5, y: 4)
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.34), Color(white: 0.14)],
                                     startPoint: .top, endPoint: .bottom))
                .padding(10)
            Capsule()
                .fill(Color.white)
                .frame(width: 2.5, height: 11)
                .offset(y: -(diameter / 2 - 16))
                .rotationEffect(.degrees(360 * sweep * (fraction - 0.5)))
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 1)
            .onChanged { drag in
                let start = dragStart ?? value
                dragStart = start
                let movement = Double(drag.translation.width - drag.translation.height)
                set(start + movement / 180 * span)
            }
            .onEnded { _ in dragStart = nil })
        .onTapGesture(count: 2) { value = defaultValue }
    }

    private var arcStroke: StrokeStyle { StrokeStyle(lineWidth: 2.5, lineCap: .round) }

    private func arc(to end: Double) -> some Shape {
        Circle().trim(from: 0, to: sweep * end).rotation(.degrees(135))
    }

    private func set(_ newValue: Double) {
        value = min(max(newValue, range.lowerBound), range.upperBound)
    }
}

/// Lights while a note is held on `route` and fades after release. Reads `NoteActivity` on its
/// own capped timeline so notes never invalidate the SwiftUI hierarchy from the playback tick.
struct NoteLED: View {
    let route: Route
    let color: Color
    let running: Bool
    let activity: NoteActivity

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running)) { _ in
            let level = running ? activity.level(route, at: ProcessInfo.processInfo.systemUptime) : 0
            Circle()
                .fill(RadialGradient(colors: [.white, color], center: .center, startRadius: 0, endRadius: 6))
                .overlay(Circle().fill(Color.black.opacity(0.72 * (1 - level))))
                .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 1))
                .shadow(color: color.opacity(level), radius: 7)
        }
        .frame(width: 12, height: 12)
        .accessibilityHidden(true)
    }
}

/// A recessed tempo readout beside a console-style fader. Click or drag anywhere on the fader.
struct TempoFader: View {
    @Binding var bpm: Double
    let range: ClosedRange<Double>
    @Environment(\.isEnabled) private var isEnabled

    private let capWidth: CGFloat = 14
    private let height: CGFloat = 28
    private var fraction: Double { (bpm - range.lowerBound) / (range.upperBound - range.lowerBound) }

    var body: some View {
        HStack(spacing: 12) {
            readout
            fader
                .accessibilityRepresentation {
                    Slider(value: $bpm, in: range, step: 1) { Text("Tempo") }
                }
        }
        .opacity(isEnabled ? 1 : 0.55)
    }

    private var readout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("\(Int(bpm))")
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.readout)
                .frame(width: 28, alignment: .trailing)
            Text("BPM").font(Theme.labelFont).foregroundColor(Theme.engraving)
        }
        .padding(.horizontal, 9)
        .frame(height: height)
        .recessed()
        .accessibilityHidden(true)
    }

    private var fader: some View {
        GeometryReader { geometry in
            let travel = geometry.size.width - capWidth
            let capX = capWidth / 2 + travel * fraction
            ZStack(alignment: .leading) {
                ticks(travel: travel)
                Capsule().fill(Color.black.opacity(0.7))
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .frame(height: 5)
                Capsule().fill(Theme.readout.opacity(0.85))
                    .frame(width: max(capX, 0), height: 3)
                    .shadow(color: Theme.readout.opacity(0.6), radius: 3)
                    .padding(.leading, 1)
                cap.offset(x: capX - capWidth / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let position = (drag.location.x - capWidth / 2) / max(travel, 1)
                let span = range.upperBound - range.lowerBound
                let value = (range.lowerBound + Double(position) * span).rounded()
                bpm = min(max(value, range.lowerBound), range.upperBound)
            })
        }
        .frame(height: height)
    }

    /// Fine marks every 5 BPM and longer marks every 20, lined up with the center of the cap.
    private func ticks(travel: CGFloat) -> some View {
        Canvas { context, size in
            let span = range.upperBound - range.lowerBound
            let middle = size.height / 2
            for value in stride(from: 5 * (range.lowerBound / 5).rounded(.up), through: range.upperBound, by: 5) {
                let x = capWidth / 2 + travel * (value - range.lowerBound) / span
                let major = value.truncatingRemainder(dividingBy: 20) == 0
                let inner: CGFloat = 6
                let outer: CGFloat = major ? 13 : 9
                var marks = Path()
                marks.move(to: CGPoint(x: x, y: middle - outer))
                marks.addLine(to: CGPoint(x: x, y: middle - inner))
                marks.move(to: CGPoint(x: x, y: middle + inner))
                marks.addLine(to: CGPoint(x: x, y: middle + outer))
                context.stroke(marks, with: .color(.white.opacity(major ? 0.42 : 0.2)), lineWidth: 1)
            }
        }
    }

    private var cap: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.62), Color(white: 0.3), Color(white: 0.5)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(Color.white.opacity(0.28), lineWidth: 0.5))
            .overlay(Rectangle().fill(Color.white).frame(width: 1.5).padding(.vertical, 5))
            .frame(width: capWidth, height: height)
            .shadow(color: .black.opacity(0.7), radius: 3, y: 2)
    }
}

/// Floating glass buttons beside a recessed hardware status display.
struct TransportBar: View {
    @ObservedObject var session: Session

    private var lamp: Color {
        session.fault ? .red : session.running ? .green : Color(white: 0.3)
    }

    var body: some View {
        HStack(spacing: 14) {
            GlassGroup {
                HStack(spacing: 6) {
                    Button {
                        session.play(session.tracks, bpm: session.bpm, root: session.root, scale: session.scale)
                    } label: {
                        Label("Play", systemImage: "play.fill")
                    }
                    .glassButton(prominent: true)
                    .tint(.green)
                    .keyboardShortcut(.defaultAction)
                    .disabled(session.running || session.fault || session.midi.status != 0)

                    Button { session.stop() } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .glassButton()
                    .keyboardShortcut(.escape)

                    Button { session.stop(panic: true) } label: {
                        Label("Panic", systemImage: "exclamationmark.triangle.fill")
                    }
                    .glassButton()
                    .tint(.red)
                    .keyboardShortcut("p", modifiers: [.command, .shift])

                    if session.fault {
                        Button("Clear After Hardware Reset") { session.confirmReset = true }
                            .glassButton()
                    }
                }
                .controlSize(.large)
            }
            .fixedSize()
            statusDisplay
        }
    }

    private var statusDisplay: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(lamp)
                .frame(width: 8, height: 8)
                .shadow(color: session.running || session.fault ? lamp : .clear, radius: 5)
                .accessibilityHidden(true)
            Text(session.message)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundColor(session.fault ? Color(red: 1, green: 0.55, blue: 0.5) : Theme.readout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minHeight: 36)
        .recessed()
    }
}

struct TrackStrip: View {
    @Binding var track: Track
    let outputs: [Destination]
    let running: Bool
    let activity: NoteActivity

    let fault: Bool
    let display: PlaybackDisplay
    var beatMask: [Bool]? = nil
    let rotate: (Int) -> Void
    let reroll: () -> Void
    let remove: () -> Void
    let changeVibe: (UInt8, Int) -> Void

    private var accent: Color { Theme.accent(track.profile) }

    var body: some View {
        VStack(spacing: 6) {
            header
            HStack(alignment: .top, spacing: 12) {
                panel.frame(maxWidth: .infinity)
                if track.usesPreview {
                    VStack(spacing:10) {
                        InternalPanel(track: $track, running: running)
                        TrackMixerPanel(track:$track)
                    }.disabled(fault)
                } else if track.profile == .software {
                    Text("generic MIDI output · notes and velocity\nchoose a virtual MIDI port or DAW destination")
                        .font(.caption).foregroundColor(.secondary).padding(14).frame(width: 290)
                } else {
                VibesPanel(track: $track, available: !fault && !track.usesPreview
                           && outputs.contains(where: { $0.id == track.destination }), change: changeVibe)
                }
            }
        }
    }

    private func sourceButton(_ title: String, software: Bool) -> some View {
        Button { track.selectSoftware(software) } label: {
            Text(title).font(.callout).lineLimit(1)
                .frame(width: 74, height: 26)
                .background(track.usesPreview == software ? Color.accentColor : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Use \(title)")
            .accessibilityValue(track.usesPreview == software ? "Selected" : "Not selected")
    }

    private var header: some View {
        HStack(spacing: 12) {
            NoteLED(route: track.route, color: accent, running: running, activity: activity)
            Toggle("Enable", isOn: $track.enabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(fault)
            HStack(spacing: 2) {
                sourceButton("Software", software: true)
                sourceButton("MIDI", software: false)
            }
            .padding(2)
            .background(Color.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
            .disabled((running && track.enabled) || fault)
            if track.usesPreview {
                Picker("Voice", selection: $track.internalSettings.sound) {
                    ForEach(InternalSound.allCases) { sound in
                        Text(sound == .profile ? track.displayNameForProfile : sound.rawValue).tag(sound)
                    }
                }.labelsHidden().fixedSize().disabled(fault)
            } else {
            Picker("Profile", selection: Binding(
                get: { track.profile },
                set: { profile in
                    track.vibeValues = [:]
                    track.vibeGroup = ""
                    track.profile = profile
                    track.low = profile.range.lowerBound
                    track.high = profile.range.upperBound
                })) {
                ForEach(Profile.allCases) { Text($0 == .software ? "Generic MIDI" : $0.rawValue).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled((running && track.enabled) || fault)
            }
            Spacer()
            if !track.usesPreview {
            Picker("Output", selection: Binding(
                get: { track.destination },
                set: { track.destination = $0; track.vibeValues = [:] })) {
                Text("Select output").tag(UInt32(0))
                if !outputs.isEmpty { Divider() }
                ForEach(outputs) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .frame(maxWidth: 280)
            .disabled((running && track.enabled) || fault)
            Stepper(track.usesPreview ? "Ch –" : "Ch \(track.channel)", value: Binding(
                get: { track.channel },
                set: { track.channel = $0; track.vibeValues = [:] }), in: 1...16)
                .font(.callout.monospacedDigit())
                .fixedSize()
                .disabled(track.usesPreview || (running && track.enabled) || fault)
            }
            Button(action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.plain)
                .font(.title3)
                .disabled(fault)
                .accessibilityLabel("Remove synth")
                .help("Remove this synth. Only this synth’s held notes are released.")
        }
        .frame(height: 32)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassSurface(Capsule(), tint: track.enabled ? accent.opacity(0.28) : nil)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("rhythm & pitch").font(.system(.headline, design: .monospaced))
            HStack(alignment: .center, spacing: 16) {
                LiveRingView(ring: track.ring, route: track.route, enabled: track.enabled, accent: accent, display: display, mask: beatMask)
                    .opacity(beatMask != nil || track.euclidean ? 1 : 0.25)
                    .accessibilityHidden(beatMask == nil && !track.euclidean)
                Knob(label: track.euclidean ? "Hit chance" : "Density", value: $track.density, range: 0...1,
                     defaultValue: 0.5, accent: accent)
                    .disabled(fault)
                Knob(label: "Gate", value: $track.gate, range: 0.05...0.95,
                     defaultValue: 0.65, accent: accent)
                    .disabled(fault)
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Step", selection: $track.division) {
                        Text("Quarter").tag(1)
                        Text("Eighth").tag(2)
                        Text("Sixteenth").tag(4)
                    }
                    .pickerStyle(.segmented)
                    if track.profile == .phase8 && track.usesPreview {
                        Text("Preview plays the eight resonator slots in the current key and scale.")
                            .font(.caption).foregroundColor(.secondary)
                    } else if track.profile == .phase8 {
                        Toggle("Static +2 octaves (60–67)", isOn: $track.transpose)
                        Text("Static assignment required. Standard mapping uses MIDI 36–43.")
                            .font(.caption).foregroundColor(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Stepper("Low MIDI note \(track.low)", value: $track.low, in: 0...127)
                            Stepper("High MIDI note \(track.high)", value: $track.high, in: 0...127)
                        }
                        .font(.callout.monospacedDigit())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .disabled(fault)
            }
            HStack {
                Picker("harmony", selection: $track.harmonyRole) {
                    ForEach(HarmonyRole.allCases.filter { $0 != .chords || track.usesPreview || track.profile == .matriarch || track.profile == .software }) {
                        Text($0.rawValue).tag($0)
                    }
                }.frame(width: 230)
                if track.harmonyRole == .tones {
                    Text("chord tones \(Int(track.chordBias * 100))%").font(.caption)
                    Slider(value: $track.chordBias, in: 0...1)
                }
                if track.harmonyRole == .chords && !track.usesPreview && track.profile == .matriarch {
                    Text("set Matriarch VOICE MODE to 4; envelopes/filter are shared").font(.caption).foregroundColor(.secondary)
                }
            }.disabled(fault || track.profile == .phase8 || (track.usesPreview && track.internalSettings.sound.percussion))
            if track.profile == .matriarch && track.harmonyRole == .chords {
                Toggle("hold shared notes across chords", isOn: Binding(get: { track.holdCommon ?? false }, set: { track.holdCommon = $0 }))
                Picker("new notes per transition", selection: Binding(get: { track.newNotes ?? 3 }, set: { track.newNotes = $0 })) {
                    Text("1").tag(1); Text("1–2").tag(2); Text("1–3").tag(3)
                }
            }
            DanceControls(track: $track).disabled(fault)
            if let beatMask { Text("\((track.dance?.family ?? .off) != .off ? "essence cycle" : "beat pattern") · \(beatMask.count) positions · generated variations may add or skip hits").font(.caption).foregroundColor(.mint) }
            ringControls
            Toggle("mute", isOn: $track.muted).disabled(fault)
            Toggle("use coin / dice chain", isOn: $track.useChance).disabled(fault)
            NoiseEditor(track: $track, fault: fault)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassPanel()
    }

    private var ringControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
            Toggle(beatMask == nil ? "Ring" : "Stored ring", isOn: $track.euclidean).disabled(fault || beatMask != nil)
            Stepper("\(track.ring.steps) steps", value: $track.ring.steps, in: 1...32)
                .onChange(of: track.ring.steps) { steps in
                    track.ring.hits = min(track.ring.hits, steps)
                    rotate(min(track.ring.rotation, steps - 1))
                }
                .disabled(fault || beatMask != nil || !track.euclidean)
            Stepper("\(track.ring.hits) hits", value: $track.ring.hits, in: 0...track.ring.steps)
                .disabled(fault || beatMask != nil || !track.euclidean)
            Stepper("Rotate \(track.ring.rotation)", value: Binding(
                get: { track.ring.rotation }, set: rotate), in: 0...(track.ring.steps - 1))
                .disabled(fault || beatMask != nil || !track.euclidean)
            }
            HStack(spacing: 14) {
            Toggle("Lock", isOn: $track.locked).disabled(fault)
            Button("Reroll Pitch", action: reroll)
                .glassButton()
                .disabled(running || fault || track.locked)
            }
        }
        .font(.callout.monospacedDigit())
    }

}

struct RingView: View {
    let ring: Ring
    let playhead: Int?
    let accent: Color
    var mask: [Bool]? = nil
    private var pattern: [Bool] { mask ?? (0..<ring.steps).map { ring.contains($0) } }

    var body: some View {
        Canvas { context, size in
            drawRing(in: context, size: size)
        }
        .frame(width: 98, height: 98)
        .accessibilityLabel("\(pattern.filter { $0 }.count) hits over \(pattern.count) steps")
    }

    private func drawRing(in context: GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius: CGFloat = min(size.width, size.height) / 2 - 8
        let circle = CGRect(x: center.x - radius, y: center.y - radius,
                            width: radius * 2, height: radius * 2)
        context.stroke(Path(ellipseIn: circle), with: .color(.secondary.opacity(0.35)))
        for step in pattern.indices {
            let angle = Double(step) * 2 * Double.pi / Double(pattern.count) - Double.pi / 2
            let point = CGPoint(x: center.x + CGFloat(cos(angle)) * radius,
                                y: center.y + CGFloat(sin(angle)) * radius)
            let hit = pattern[step]
            let active = step == playhead
            let diameter: CGFloat = active ? 9 : hit ? 7 : 4
            let dot = CGRect(x: point.x - diameter / 2, y: point.y - diameter / 2,
                             width: diameter, height: diameter)
            let color: Color = active ? .orange : hit ? accent : .secondary
            context.fill(Path(ellipseIn: dot), with: .color(color))
        }
        context.draw(Text("\(pattern.filter { $0 }.count)/\(pattern.count)").font(.caption.monospaced()), at: center)
    }
}

struct LiveRingView: View {
    let ring: Ring
    let route: Route
    let enabled: Bool
    let accent: Color
    @ObservedObject var display: PlaybackDisplay
    var mask: [Bool]? = nil
    var body: some View {
        RingView(ring: ring, playhead: enabled ? display.positions[route] : nil, accent: accent, mask: display.essenceMasks[route] ?? mask)
    }
}

struct DanceControls: View {
    @Binding var track: Track
    private var settings: Binding<DanceSettings> {
        Binding(get: { track.dance ?? DanceSettings() }, set: { track.dance = $0 })
    }
    var body: some View {
        DisclosureGroup("essence") {
            VStack(alignment: .leading) {
                Picker("essence", selection: settings.family) {
                    ForEach(DanceFamily.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                if settings.wrappedValue.family != .off {
                    Text(settings.wrappedValue.family.description).font(.caption).foregroundColor(.secondary)
                    if settings.wrappedValue.family == .modalDance {
                    Picker("style", selection: settings.style) {
                        ForEach(DanceStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    }
                    if settings.wrappedValue.family.modal {
                    Picker("mode", selection: settings.mode) {
                        ForEach(MaqamColor.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    } else {
                        Picker("pitch color", selection: Binding(get: { settings.wrappedValue.collection ?? settings.wrappedValue.family.defaultScale }, set: { settings.wrappedValue.collection = $0 })) {
                            ForEach(Scale.allCases) { Text($0.label.lowercased()).tag($0) }
                        }
                    }
                    Picker("part", selection: settings.part) {
                        ForEach(DancePart.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    amount("ornamentation", settings.ornament)
                    amount("rhythmic complexity", settings.complexity)
                    amount("melodic intensity", settings.intensity)
                    amount("pitch-bend depth", settings.bend)
                    amount("call-response frequency", settings.response)
                    Stepper("phrase cycles \(settings.wrappedValue.phrase)", value: settings.phrase, in: 2...8)
                    amount("drone intensity / duration", settings.drone)
                    if settings.wrappedValue.part == .drone {
                        Toggle("fifth pedal", isOn:Binding(get:{settings.wrappedValue.fifth ?? false},set:{settings.wrappedValue.fifth = $0}))
                    }
                    amount("improvisation", settings.variation)
                    if settings.wrappedValue.family == .acid {
                        amount("accent", settings.accent)
                        amount("slide probability", settings.slide)
                    }
                    Toggle("receiver bend range matched", isOn: settings.bendReady)
                    Stepper("receiver bend range ±\(settings.wrappedValue.bendRange) semitones", value: settings.bendRange, in: 1...12)
                    if settings.wrappedValue.family.modal { Toggle("microtonal color", isOn: settings.microtonal) }
                    Text("sirin: lead · matriarch: drone / ostinato · phase8: percussion slots. use separate output/channel per part; match the receiver bend range manually. software preview and phase8 use 12-tet / slot fallback. settings latch each cycle; mute stops immediately.")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
        }
    }
    private func amount(_ label: String, _ value: Binding<Double>) -> some View {
        HStack { Text(label).frame(width: 165, alignment: .leading); Slider(value:value,in:0...1) }
    }
}
