import SwiftUI

struct VisualizerSettings {
    var color = Color(red: 0.15, green: 0.85, blue: 0.72)
    var style = 0
    var motion = 0.45
    var glow = 0.65
    var lineWeight = 2.5
    var rings = true, waves = true, dice = true, labels = true
    var controls = true
    var backgroundOnly = false
}

extension Session {
    func recordVisualDie(sides: Int, face: Int) {
        visualDieSides = sides; visualDieFace = face + 1; visualRollSerial &+= 1
    }
}

/// Visual state only. No audio capture, scheduling, or random-stream consumption.
struct VisualizerView: View {
    @ObservedObject var session: Session
    @ObservedObject var display: PlaybackDisplay
    @Binding var settings: VisualizerSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("S I G N A L   G A R D E N").font(.caption.monospaced()).foregroundColor(.mint)
                Spacer()
                Toggle("Background only", isOn: $settings.backgroundOnly).toggleStyle(.button)
                Text("turn \(display.turns + 1) · \(session.tracks.filter(\.enabled).count) voices").font(.caption.monospaced()).foregroundColor(.secondary)
                Button(settings.controls ? "Hide visual controls" : "Visual controls") { settings.controls.toggle() }.glassButton()
            }
            if settings.controls && !settings.backgroundOnly {
                VStack(spacing: 10) {
                HStack(spacing: 14) {
                    Picker("Scene", selection: $settings.style) { Text("Orbits").tag(0); Text("Bloom").tag(1) }.frame(width: 165)
                    ColorPicker("Color", selection: $settings.color, supportsOpacity: false).fixedSize()
                    VStack { Text("Motion").font(.caption); Slider(value: $settings.motion) }.frame(width: 90)
                    VStack { Text("Glow").font(.caption); Slider(value: $settings.glow) }.frame(width: 90)
                    VStack { Text("Line weight").font(.caption); Slider(value: $settings.lineWeight, in: 1...6).accessibilityLabel("Visualizer line weight") }.frame(width: 110)
                }
                HStack(spacing: 14) {
                    Toggle("Rings", isOn: $settings.rings)
                    Toggle("Waves", isOn: $settings.waves)
                    Toggle("Dice", isOn: $settings.dice)
                    Toggle("Labels", isOn: $settings.labels)
                    Button("Reset") { settings = VisualizerSettings() }.glassButton()
                }
                }.padding(10).glassPanel()
            }
            GeometryReader { geometry in
                ZStack {
                    Color.clear
                    if !settings.backgroundOnly {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !session.running || reduceMotion)) { _ in
                        Canvas { context, size in
                            draw(context: context, size: size)
                        }
                    }
                    if settings.dice {
                        VStack(spacing: 6) {
                            ZStack {
                                DiceIcon(sides: session.visualDieSides).frame(width: 72, height: 72).opacity(0.85)
                                if let face = session.visualDieFace {
                                    Text("\(face)").font(.title2.bold().monospaced()).foregroundColor(.white)
                                        .padding(4).background(.black.opacity(0.65), in: Circle())
                                }
                            }
                            if settings.labels {
                                Text(session.visualDieFace == nil ? "chance is waiting" : "d\(session.visualDieSides) · roll \(session.visualRollSerial)")
                                    .font(.caption2.monospaced()).foregroundColor(.secondary)
                            }
                        }
                    }
                    if settings.labels {
                        VStack {
                            HStack {
                                Text(session.algorhythm.enabled ? display.ensembleScene : "live composition")
                                Spacer()
                                Text(session.running ? "LIVE · MIDI + INTERNAL" : "READY")
                            }
                            Spacer()
                            HStack {
                                Text(session.rollResult).lineLimit(2)
                                Spacer()
                                Text("\(session.motions.filter(\.enabled).count) waves · \(session.turnEvents.count) turn events")
                            }
                        }.font(.caption.monospaced()).foregroundColor(.secondary).padding(20)
                    }
                    }
                }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Composition visualizer. Sequencer rings, live wave values and last dice result. No audio input required.")
            }
        }
    }

    private func draw(context: GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let extent = max(10, min(size.width, size.height) * 0.43)
        let elapsed = display.seconds
        let drift = reduceMotion ? 0 : elapsed * settings.motion * 0.035
        let tracks = Array(session.tracks.prefix(16))
        let now = ProcessInfo.processInfo.systemUptime
        // A seeded, stationary star field consumes no musical RNG.
        for i in 0..<64 {
            let x = Double((i * 7919 + session.seed % 997) % 997) / 997 * size.width
            let y = Double((i * 3571 + session.seed % 991) % 991) / 991 * size.height
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.5, height: 1.5)), with: .color(settings.color.opacity(0.16)))
        }
        if settings.waves {
            for (i, wave) in session.motions.filter(\.enabled).prefix(8).enumerated() {
                let value = display.waveValues[wave.id] ?? wave.raw(cycle: 0)
                var path = Path()
                for step in 0...180 {
                    let angle = Double(step) / 180 * .pi * 2
                    let radius = extent * (0.35 + Double(i) * 0.055 + 0.05 * sin(angle * 3 + drift + value * .pi * 2))
                    let p = CGPoint(x: center.x + cos(angle) * radius * 1.3, y: center.y + sin(angle) * radius)
                    if step == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                context.stroke(path, with: .color(settings.color.opacity(0.45 + value * 0.4)), lineWidth: settings.lineWeight * (0.8 + settings.glow))
            }
        }
        guard settings.rings else { return }
        for (i, track) in tracks.enumerated() {
            let mask = display.essenceMasks[track.route] ?? track.essenceMask ?? session.rhythmPart(track)?.mask ?? (0..<track.ring.steps).map { track.ring.contains($0) }
            guard !mask.isEmpty else { continue }
            let radius = extent * (0.45 + 0.5 * Double(i + 1) / Double(max(1, tracks.count)))
            let angleOffset = -.pi / 2 + drift * (i % 2 == 0 ? 1 : -1)
            let activity = session.running && track.enabled ? session.activity.level(track.route, at: now, fade: 0.6) : 0
            let color = i % 3 == 0 ? settings.color : i % 3 == 1 ? Color.orange : Color(red: 0.6, green: 0.6, blue: 1)
            let alpha = track.enabled ? 0.65 : 0.18
            var orbit = Path()
            for step in 0...180 {
                let angle = Double(step) / 180 * .pi * 2 + angleOffset
                let bloom = settings.style == 1 ? 1 + 0.13 * sin(angle * Double(3 + i % 4) + drift) : 1
                let r = radius * bloom
                let p = CGPoint(x: center.x + cos(angle) * r * 1.35, y: center.y + sin(angle) * r)
                if step == 0 { orbit.move(to: p) } else { orbit.addLine(to: p) }
            }
            context.stroke(orbit, with: .color(color.opacity(alpha * 0.7)), lineWidth: settings.lineWeight)
            for step in mask.indices {
                let angle = Double(step) / Double(mask.count) * .pi * 2 + angleOffset
                let bloom = settings.style == 1 ? 1 + 0.13 * sin(angle * Double(3 + i % 4) + drift) : 1
                let r = radius * bloom
                let p = CGPoint(x: center.x + cos(angle) * r * 1.35, y: center.y + sin(angle) * r)
                let active = track.enabled && display.positions[track.route] == step
                let diameter = active ? 6 + activity * 5 : mask[step] ? 4.0 : 1.8
                if active {
                    let halo = diameter * (2 + settings.glow * 2)
                    context.fill(Path(ellipseIn: CGRect(x: p.x-halo/2, y: p.y-halo/2, width: halo, height: halo)), with: .color(color.opacity(0.12)))
                }
                context.fill(Path(ellipseIn: CGRect(x: p.x-diameter/2, y: p.y-diameter/2, width: diameter, height: diameter)),
                             with: .color(active ? .white : color.opacity(mask[step] ? alpha : alpha * 0.25)))
            }
            if settings.labels {
                let labelAngle = angleOffset + Double(i) * 0.55
                let p = CGPoint(x: center.x + cos(labelAngle) * radius * 1.35, y: center.y + sin(labelAngle) * radius - 12)
                context.draw(Text(track.displayName).font(.system(size: 9, design: .monospaced)).foregroundColor(color.opacity(alpha)), at: p, anchor: .leading)
            }
        }
    }
}
