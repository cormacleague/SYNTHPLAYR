import SwiftUI
private typealias ThemeState<Value> = SwiftUI.State<Value>

enum Theme {
    static let ink = Color(red: 0.04, green: 0.04, blue: 0.06)
    static let panelTop = Color(red: 0.17, green: 0.17, blue: 0.19)
    static let panelBottom = Color(red: 0.09, green: 0.09, blue: 0.11)
    static let engraving = Color.secondary
    static let readout = Color(red: 0.72, green: 0.95, blue: 0.82)
    static let labelFont = Font.system(size: 10, weight: .semibold, design: .monospaced)

    static func accent(_ profile: Profile) -> Color {
        switch profile {
        case .matriarch: Color(red: 1.0, green: 0.62, blue: 0.2)
        case .sirin: Color(red: 0.25, green: 0.8, blue: 1.0)
        case .software: Color.mint
        case .phase8: Color(red: 1.0, green: 0.3, blue: 0.62)
        }
    }
}

/// Lets neighboring glass shapes blend into each other, where Liquid Glass is available.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    func glassPanel() -> some View {
        glassSurface(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// The dark inset behind hardware-style displays.
    func recessed() -> some View {
        background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.65))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1))
        )
    }

    /// A glass button, or a standard bordered one on older compilers and systems.
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else {
            borderedButton(prominent: prominent)
        }
        #else
        borderedButton(prominent: prominent)
        #endif
    }

    @ViewBuilder
    private func borderedButton(prominent: Bool) -> some View {
        if prominent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }

    func glassSurface<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {
        modifier(AppearanceSurface(shape: shape, tint: tint))
    }
}

private struct AppearanceSurface<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    @Environment(\.appAppearance) private var appearance
    @ViewBuilder func body(content: Content) -> some View {
        if appearance.pixel {
            content.font(.system(.body, design:.monospaced))
                .background(appearance.panel, in: PixelPanelShape())
                .overlay(PixelPanelShape().stroke(appearance.edge,lineWidth:2).allowsHitTesting(false))
        } else if appearance == .aurora {
            #if compiler(>=6.2)
            if #available(macOS 26, *) { content.glassEffect(Glass.regular.tint(tint), in: shape) }
            else { content.background(.ultraThinMaterial, in: shape) }
            #else
            content.background(.ultraThinMaterial, in: shape)
            #endif
        } else {
            content.background(appearance.panel, in: shape)
                .overlay(shape.stroke(appearance.edge, lineWidth: 1).allowsHitTesting(false))
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case aurora = "Aurora · original"
    case dark = "Dark · teal ink"
    case light = "Light · amber paper"
    case paint = "Paint · teal splash"
    case code = "Code Rain · teal symbols"
    case kelp = "Kelp · amber sea"
    case pixel8 = "8-bit · teal quest"
    case pixel16 = "16-bit · amber dream"
    var pixel: Bool { self == .pixel8 || self == .pixel16 }
    var id: String { rawValue }
    var label: String {
        switch self {
        case .aurora: return "aurora"
        case .dark: return "dark"
        case .light: return "light"
        case .paint: return "paint"
        case .code: return "code rain"
        case .kelp: return "kelp forest"
        case .pixel8: return "8-bit · teal quest"
        case .pixel16: return "16-bit · amber dream"
        }
    }
    var controlTint: Color {
        switch self {
        case .aurora: return Color(red: 0.68, green: 0.73, blue: 0.75)
        case .dark: return Color(red: 0.36, green: 0.62, blue: 0.59)
        case .light: return Color(red: 0.08, green: 0.36, blue: 0.33)
        case .paint: return .teal
        case .code: return Color(red: 0.39, green: 0.65, blue: 0.48)
        case .kelp: return Color(red: 0.67, green: 0.66, blue: 0.39)
        case .pixel8: return Color(red:0.25,green:0.91,blue:0.79)
        case .pixel16: return Color(red:1,green:0.7,blue:0.28)
        }
    }
    var panel: Color {
        if self == .pixel16 { return Color(red:0.13,green:0.085,blue:0.06).opacity(0.95) }
        return self == .light ? Color(red: 0.99, green: 0.96, blue: 0.87).opacity(0.94)
                      : Color(red: 0.035, green: 0.085, blue: 0.085).opacity(0.93)
    }
    var edge: Color { pixel ? controlTint.opacity(0.55) : self == .light ? .orange.opacity(0.22) : .teal.opacity(0.22) }
}
private struct AppearanceKey: EnvironmentKey { static let defaultValue = AppAppearance.aurora }
extension EnvironmentValues {
    var appAppearance: AppAppearance {
        get { self[AppearanceKey.self] }
        set { self[AppearanceKey.self] = newValue }
    }
}

struct AppearanceBackground: View {
    let appearance: AppAppearance
    let tracks: [Track]
    let running: Bool
    let activity: NoteActivity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ThemeState private var paintEnergy: [UUID: Double] = [:]
    @ThemeState private var paintUpdateTime: Double?
    var body: some View {
        switch appearance {
        case .aurora: ReactiveBackground(tracks: tracks, running: running, activity: activity)
        case .dark:
            ZStack {
            LinearGradient(colors: [Color(red: 0.025, green: 0.065, blue: 0.065), Color(red: 0.035, green: 0.04, blue: 0.04), Color(red: 0.085, green: 0.065, blue: 0.035)], startPoint: .topLeading, endPoint: .bottomTrailing)
            noteGlow
            }
        case .light:
            ZStack {
            LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.83), Color(red: 0.93, green: 0.96, blue: 0.9), Color(red: 0.91, green: 0.82, blue: 0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
            noteGlow
            }
        case .pixel8, .pixel16:
            TimelineView(.animation(minimumInterval:1.0/12,paused:!running || reduceMotion)) { timeline in
                Canvas { context,size in
                    pixels(context,size:size,time:running && !reduceMotion ? floor(timeline.date.timeIntervalSinceReferenceDate*4)/4 : 0)
                }
            }
        case .paint, .code, .kelp:
            ZStack {
                Color(red: 0.02, green: 0.055, blue: 0.06)
                TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !running)) { timeline in
                    Canvas { context, size in
                        let seconds = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                        if appearance == .paint { paint(context, size: size, time: seconds) }
                        else if appearance == .kelp { kelp(context, size: size, time: seconds) }
                        else { rain(context, size: size, time: seconds) }
                    }
                    .onChange(of: timeline.date) { _ in
                        if appearance == .paint || appearance == .kelp { smoothPaintEnergy() }
                    }
                }
            }
        }
    }
    // The same successful note messages drive MIDI and internal visuals. Smooth
    // attack/release envelopes avoid flashes and never touch the musical RNG.
    private func noteLevels() -> [Double] {
        guard running else { return [] }
        let now = ProcessInfo.processInfo.systemUptime
        let solo = tracks.contains { $0.enabled && $0.usesPreview && $0.mix.solo }
        return tracks.map { track in
            guard track.enabled, !track.muted, !(solo && track.usesPreview && !track.mix.solo) else { return 0 }
            let recent = activity.recentOnsets(track.route, limit: 1).last
            let age = recent.map { max(0, now - $0.time) } ?? 100
            let attack = min(1, age / 0.12)
            let held = activity.level(track.route, at: now, fade: 1.2)
            let pulse = exp(-age / 0.8) * attack
            return min(1, held * attack * 0.55 + pulse * 0.45)
        }
    }
    private var noteGlow: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !running)) { _ in
            Canvas { context, size in
                let levels = noteLevels()
                for (i, level) in levels.enumerated() where level > 0.001 {
                    let center = CGPoint(x: size.width * (0.15 + Double(i % 4) * 0.23), y: size.height * (0.2 + Double(i % 3) * 0.3))
                    let radius = max(size.width, size.height) * 0.45
                    let color: Color = i % 4 == 3 ? .orange : .teal
                    let opacity = min(0.1, level * (appearance == .light ? 0.07 : 0.1)) / sqrt(Double(max(1, levels.count)))
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(Gradient(colors: [color.opacity(opacity), .clear]), center: center, startRadius: 0, endRadius: radius))
                }
            }
        }
    }
    // Slow visual inertia: note attacks cannot flash or abruptly resize the paint.
    private func smoothPaintEnergy() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.2, max(0, now - (paintUpdateTime ?? now)))
        paintUpdateTime = now
        let targets = noteLevels()
        var next: [UUID: Double] = [:]
        for (index, track) in tracks.enumerated() where track.enabled {
            let target = index < targets.count ? targets[index] : 0
            let previous = paintEnergy[track.id] ?? 0
            let seconds = target > previous ? 2.5 : 4.5
            next[track.id] = previous + (target - previous) * (1 - exp(-dt / seconds))
        }
        paintEnergy = next
    }
    // Stable per-voice placement: adding/removing a neighbour doesn't move existing objects.
    private func visualSeed(_ track: Track) -> Int {
        track.id.uuidString.utf8.reduce(0) { ($0 * 31 + Int($1)) % 100003 }
    }
    private func paint(_ context: GraphicsContext, size: CGSize, time: Double) {
        let colors: [Color] = [.teal, .mint, .teal, .orange, .teal, Color(red: 0.8, green: 0.55, blue: 0.15)]
        for track in tracks where track.enabled {
            let i = visualSeed(track)
            let drift = reduceMotion ? 0.0 : min(size.width, size.height) * 0.018
            let x = Double((i * 271 + 73) % 997) / 997 * size.width + drift * sin(time * 0.07 + Double(i))
            let y = Double((i * 419 + 91) % 991) / 991 * size.height + drift * cos(time * 0.05 + Double(i) * 1.7)
            let center = CGPoint(x: x, y: y)
            let energy = paintEnergy[track.id] ?? 0
            let pulse = reduceMotion ? 1 : 1 + 0.018 * sin(time * 0.12 + Double(i)) + energy * 0.035
            let radius = min(size.width, size.height) * (0.1 + Double(i % 4) * 0.025) * pulse
            var path = Path()
            for n in 0...120 {
                let angle = Double(n) / 120 * .pi * 2
                let flow = reduceMotion ? 0 : time * 0.065 + energy * 0.2
                let r = radius * (0.83 + 0.12 * sin(angle * 3 + Double(i) + flow) + 0.06 * cos(angle * 5 - flow))
                let p = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                if n == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
            context.fill(path, with: .color(colors[i % colors.count].opacity(i % 3 == 0 ? 0.36 : 0.22)))
            for dot in 0..<7 {
                let angle = Double(dot) * 2.399 + Double(i)
                let r = radius * (1.05 + Double(dot % 3) * 0.15)
                let d = 4 + Double(dot % 4) * 3
                context.fill(Path(ellipseIn: CGRect(x: x + cos(angle) * r, y: y + sin(angle) * r, width: d, height: d)), with: .color(colors[i % colors.count].opacity(0.4)))
            }
        }
    }
    private func kelp(_ context: GraphicsContext, size: CGSize, time: Double) {
        let sea = Gradient(colors: [Color(red: 0.035, green: 0.26, blue: 0.28), Color(red: 0.015, green: 0.12, blue: 0.15), Color(red: 0.015, green: 0.045, blue: 0.065)])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sea, startPoint: .zero, endPoint: CGPoint(x: size.width * 0.7, y: size.height)))
        for track in tracks where track.enabled {
          for frond in 0..<3 {
            let seed = visualSeed(track)
            let i = seed + frond
            let depth = Double(i % 3) / 2
            let baseX = (Double(seed % 997) / 997 + Double(frond - 1) * 0.035) * size.width
            let height = size.height * (0.34 + Double((i * 17) % 13) / 20)
            let energy = paintEnergy[track.id] ?? 0
            let swell = reduceMotion ? 0 : (0.75 + energy * 0.25)
            let width = min(size.width, size.height) * (0.018 + depth * 0.014)
            func stem(_ t: Double) -> CGPoint {
                let bend = sin(time * 0.15 + Double(i) * 0.43 - t * 2.2)
                let current = sin(time * 0.065 + t * 1.8)
                let dx = width * t * t * (1.5 * bend + current) * swell
                return CGPoint(x: baseX + dx, y: size.height + 12 - height * t)
            }
            let amber = Color(red: 0.88 + depth * 0.1, green: 0.48 + depth * 0.12, blue: 0.12)
            var stalk = Path()
            stalk.move(to: stem(0))
            for n in 1...40 { stalk.addLine(to: stem(Double(n) / 40)) }
            context.stroke(stalk, with: .color(amber.opacity(0.17 + depth * 0.2)), style: StrokeStyle(lineWidth: 1.5 + depth * 1.5, lineCap: .round))
            for leaf in 1...13 {
                let t = Double(leaf) / 14
                let root = stem(t)
                let side = leaf % 2 == 0 ? 1.0 : -1.0
                let length = width * (0.5 + sin(t * .pi) * 1.2)
                let curl = swell * sin(time * 0.18 + Double(i) * 0.4 - t * 3) * length * 0.22
                let tip = CGPoint(x: root.x + side * length + curl, y: root.y - length * 0.8)
                var blade = Path()
                blade.move(to: root)
                blade.addQuadCurve(to: tip, control: CGPoint(x: root.x + side * length * 0.85, y: root.y + length * 0.15))
                blade.addQuadCurve(to: root, control: CGPoint(x: root.x + side * length * 0.22 + curl, y: root.y - length * 0.9))
                context.fill(blade, with: .color(amber.opacity(0.13 + depth * 0.22)))
            }
          }
        }
    }
    // Integer-grid artwork stays crisp at every window size. No bitmap assets or game art.
    private func pixels(_ context: GraphicsContext, size: CGSize, time: Double) {
        let amber = appearance == .pixel16
        let unit: CGFloat = amber ? 4 : 6
        let width = Int(ceil(size.width/unit)), height = Int(ceil(size.height/unit))
        let ink = amber ? Color(red:0.10,green:0.055,blue:0.09) : Color(red:0.015,green:0.055,blue:0.075)
        let main = appearance.controlTint
        context.fill(Path(CGRect(origin:.zero,size:size)),with:.color(ink))
        func block(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ color:Color) {
            context.fill(Path(CGRect(x:CGFloat(x)*unit,y:CGFloat(y)*unit,width:CGFloat(w)*unit,height:CGFloat(h)*unit)),with:.color(color))
        }
        // A richer layered mountain/sea horizon for 16-bit; sparse platforms for 8-bit.
        for layer in 0..<(amber ? 4 : 2) {
            for x in stride(from:0,to:max(1,width),by:2) {
                let phase = Double(x)*0.035 + Double(layer)*2.3
                let ridge = Int(Double(height)*(0.63+Double(layer)*0.075) + sin(phase)*Double(amber ? 12 : 5))
                block(x,ridge,2,max(0,height-ridge),main.opacity(0.035+Double(layer)*0.025))
                if amber && (x+layer)%8 == 0 { block(x,ridge,1,1,Color.orange.opacity(0.22)) }
            }
        }
        for star in 0..<48 {
            let x = (star*73+17)%max(1,width), y = (star*41+13)%max(1,height*3/5)
            block(x,y,1,1,(star%7 == 0 ? Color.orange : main).opacity(amber ? 0.35 : 0.22))
            if amber && star%5 == 0 { block(x-1,y,3,1,main.opacity(0.08)); block(x,y-1,1,3,main.opacity(0.08)) }
        }
        let levels = noteLevels()
        for (index,track) in tracks.enumerated() where track.enabled {
            let seed = visualSeed(track)
            let x = 8 + seed%max(1,width-24)
            let bob = reduceMotion ? 0 : Int(sin(time*0.8+Double(seed))*2)
            let y = height/3 + seed%max(1,height/3) + bob
            let energy = index < levels.count ? levels[index] : 0
            let color = (amber ? Color(red:1,green:0.68,blue:0.27) : Color(red:0.25,green:0.9,blue:0.8)).opacity(0.3+energy*0.35)
            // Original eight-pixel note sprites: a seed/crystal, not a game character.
            let sprite = amber ? ["00011000","00122100","01233210","12333321","01233210","00122100","00011000"]
                               : ["00111100","01122110","11233211","01233210","00122100","00011000"]
            for (row,line) in sprite.enumerated() {
                for (column,pixel) in line.enumerated() where pixel != "0" {
                    let shade = pixel == "3" ? Color.white.opacity(0.55) : pixel == "2" ? color : color.opacity(0.5)
                    block(x+column,y+row,1,1,shade)
                }
            }
            if amber { block(x-2,y+9,12,1,main.opacity(0.12)) }
        }
    }
    private func rain(_ context: GraphicsContext, size: CGSize, time: Double) {
        let levels = noteLevels()
        let glyphs = Array("01λΣ∆Ω∴∵≋<>[]{}アイウエオカキクケコ")
        for (index, track) in tracks.enumerated() where track.enabled {
          for stream in 0..<3 {
            let column = visualSeed(track) + stream * 113
            let energy = index < levels.count ? levels[index] : 0
            let x = (Double(column % 997) + 0.5) / 997 * size.width
            let travel = size.height + 240
            let head = (time * Double(18 + column % 5 * 7) + Double(column * 137)).truncatingRemainder(dividingBy: travel) - 40
            for row in 0..<12 {
                let y = head - Double(row * 19)
                guard y >= 0 && y <= size.height else { continue }
                let index = (column * 7 + row * 11 + Int(time / 2) % glyphs.count) % glyphs.count
                let color: Color = column % 9 == 0 ? .orange : .teal
                let text = Text(String(glyphs[index])).font(.system(size: 14, weight: row == 0 ? .bold : .regular, design: .monospaced))
                    .foregroundColor(row == 0 ? Color.mint.opacity(0.55 + energy * 0.4) : color.opacity((0.3 + energy * 0.3) * (1 - Double(row) / 12)))
                context.draw(text, at: CGPoint(x: x, y: y))
            }
          }
        }
    }
}

struct PixelPanelShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = min(8,min(rect.width,rect.height)/4)
        var p=Path()
        p.move(to:CGPoint(x:c,y:0)); p.addLine(to:CGPoint(x:rect.width-c,y:0))
        p.addLine(to:CGPoint(x:rect.width-c,y:c)); p.addLine(to:CGPoint(x:rect.width,y:c))
        p.addLine(to:CGPoint(x:rect.width,y:rect.height-c)); p.addLine(to:CGPoint(x:rect.width-c,y:rect.height-c))
        p.addLine(to:CGPoint(x:rect.width-c,y:rect.height)); p.addLine(to:CGPoint(x:c,y:rect.height))
        p.addLine(to:CGPoint(x:c,y:rect.height-c)); p.addLine(to:CGPoint(x:0,y:rect.height-c))
        p.addLine(to:CGPoint(x:0,y:c)); p.addLine(to:CGPoint(x:c,y:c)); p.closeSubpath()
        return p
    }
}
