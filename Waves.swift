import AppKit
import Metal
import QuartzCore
import SwiftUI

/// The light behind the glass: drifting ribbons, one family per track, that swell with held notes,
/// lean toward the pitch being played, and carry a ripple away from each new note.
struct ReactiveBackground: NSViewRepresentable {
    let tracks: [Track]
    let running: Bool
    let activity: NoteActivity

    func makeNSView(context: Context) -> WaveView { WaveView(activity: activity) }

    func updateNSView(_ view: WaveView, context: Context) {
        view.update(tracks.map(WaveRenderer.Input.init), running: running)
    }
}

final class WaveView: NSView {
    private let metalLayer = CAMetalLayer()
    private let renderer: WaveRenderer
    private var occlusionObserver: NSObjectProtocol?

    init(activity: NoteActivity) {
        renderer = WaveRenderer(layer: metalLayer, activity: activity)
        super.init(frame: .zero)
        wantsLayer = true
        metalLayer.isOpaque = true
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.backgroundColor = NSColor(Theme.ink).cgColor // Shown if Metal is unavailable.
        setAccessibilityHidden(true)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        if let occlusionObserver { NotificationCenter.default.removeObserver(occlusionObserver) }
        renderer.setVisible(false)
    }

    override func makeBackingLayer() -> CALayer { metalLayer }

    func update(_ inputs: [WaveRenderer.Input], running: Bool) {
        renderer.update(inputs, running: running)
    }

    override func layout() {
        super.layout()
        updateDrawableSize()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateDrawableSize()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let occlusionObserver { NotificationCenter.default.removeObserver(occlusionObserver) }
        occlusionObserver = nil
        if let window {
            occlusionObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in self?.updateVisibility() }
        }
        updateDrawableSize()
        updateVisibility()
    }

    private func updateVisibility() {
        renderer.setVisible(window?.occlusionState.contains(.visible) ?? false)
    }

    private func updateDrawableSize() {
        let scale = window?.backingScaleFactor ?? 2
        metalLayer.contentsScale = scale
        renderer.setDrawableSize(CGSize(width: bounds.width * scale, height: bounds.height * scale))
    }
}

/// Renders on its own queue. Playback ticks on the main thread and acquiring a drawable can block,
/// so nothing here may run on main or the notes would stall. All state below `queue` is confined to it.
final class WaveRenderer {
    struct Input {
        let route: Route
        let color: SIMD3<Float>
        let notes: ClosedRange<Int>
        let enabled: Bool

        init(_ track: Track) {
            route = track.route
            notes = track.noteRange
            enabled = track.enabled
            let accent = NSColor(Theme.accent(track.profile)).usingColorSpace(.sRGB) ?? .white
            color = SIMD3(Float(accent.redComponent), Float(accent.greenComponent), Float(accent.blueComponent))
        }
    }

    private struct TrackState {
        var color = SIMD3<Float>(repeating: 0.5)
        var energy: Float = 0
        var pitch: Float = 0.5
        var presence: Float = 0
    }

    private static let trackCount = 16 // Matches `trackCount` in the shader.
    private static let ripplesPerTrack = 4 // Matches `ripplesPerTrack` in the shader.
    private static let driftPerSecond = Float.pi * 2 / 90 // A full ambient loop takes 90 seconds.

    private let queue = DispatchQueue(label: "local.synthplayr.waves", qos: .userInteractive)
    private let layer: CAMetalLayer
    private let activity: NoteActivity
    private var commands: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?
    private var prepared = false
    private var timer: DispatchSourceTimer?
    private var inputs: [Input] = []
    private var states = [TrackState](repeating: TrackState(), count: WaveRenderer.trackCount)
    private var running = false
    private var visible = false
    private var phase: Float = 0
    private var lastFrame = ProcessInfo.processInfo.systemUptime

    init(layer: CAMetalLayer, activity: NoteActivity) {
        self.layer = layer
        self.activity = activity
    }

    func update(_ inputs: [Input], running: Bool) {
        queue.async { [self] in
            self.inputs = inputs
            let changed = self.running != running
            self.running = running
            if changed && visible { startTimer() }
        }
    }

    func setDrawableSize(_ size: CGSize) {
        queue.async { [self] in
            guard size.width >= 1, size.height >= 1, layer.drawableSize != size else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.drawableSize = size
            CATransaction.commit()
        }
    }

    func setVisible(_ visible: Bool) {
        queue.async { [self] in
            guard self.visible != visible else { return }
            self.visible = visible
            if visible {
                lastFrame = ProcessInfo.processInfo.systemUptime
                startTimer()
            } else {
                timer?.cancel()
                timer = nil
            }
        }
    }

    private func startTimer() {
        timer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        // The idle drift is slow enough that 30 fps saves power without looking different.
        timer.schedule(deadline: .now(), repeating: 1.0 / (running ? 60 : 30), leeway: .milliseconds(2))
        timer.setEventHandler { [weak self] in self?.frame() }
        timer.resume()
        self.timer = timer
    }

    private func prepare() {
        prepared = true
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        do {
            let library = try device.makeLibrary(source: waveShader, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "wave_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "wave_fragment")
            descriptor.colorAttachments[0].pixelFormat = layer.pixelFormat
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
            commands = device.makeCommandQueue()
            layer.device = device
        } catch {
            NSLog("Wave background unavailable: \(error)")
        }
    }

    private func frame() {
        if !prepared { prepare() }
        guard let pipeline, let commands else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = Float(min(now - lastFrame, 0.1))
        lastFrame = now
        guard layer.drawableSize.width >= 1, layer.drawableSize.height >= 1 else { return }
        let aspect = Float(layer.drawableSize.width / layer.drawableSize.height)
        let uniforms = advance(now: now, dt: dt, aspect: aspect)

        guard let drawable = layer.nextDrawable(), let buffer = commands.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    /// Eases each track toward its note state and packs the shader's `Uniforms`, every member of
    /// which is float4-aligned: globals, base, colors, params, ripples.
    private func advance(now: Double, dt: Float, aspect: Float) -> [SIMD4<Float>] {
        func ease(_ tau: Float) -> Float { 1 - exp(-dt / tau) }
        var colors: [SIMD4<Float>] = []
        var params: [SIMD4<Float>] = []
        var ripples: [SIMD4<Float>] = []
        var totalEnergy: Float = 0

        for index in 0..<Self.trackCount {
            var state = states[index]
            let input = index < inputs.count ? inputs[index] : nil
            let live = running && input?.enabled == true
            let onsets = live ? input.map { activity.recentOnsets($0.route, limit: Self.ripplesPerTrack) } ?? [] : []
            let span = input.map { Float(max($0.notes.upperBound - $0.notes.lowerBound, 1)) } ?? 1
            func position(_ note: Int) -> Float {
                guard let input else { return 0.5 }
                return min(max(Float(note - input.notes.lowerBound) / span, 0), 1)
            }

            let target: Float = live && input != nil ? Float(activity.level(input!.route, at: now, fade: 0.4)) : 0
            state.energy += (target - state.energy) * ease(target > state.energy ? 0.025 : 0.35)
            if let last = onsets.last { state.pitch += (position(last.note) - state.pitch) * ease(0.16) }
            state.presence += ((input?.enabled == true ? 1 : 0) - state.presence) * ease(0.3)
            if let input { state.color += (input.color - state.color) * ease(0.3) }
            states[index] = state
            totalEnergy += state.energy

            colors.append(SIMD4(state.color, 1))
            params.append(SIMD4(state.energy, state.pitch, state.presence, input == nil ? 0 : 1))
            for slot in 0..<Self.ripplesPerTrack {
                if slot < onsets.count, now - onsets[slot].time < 1.6 {
                    // Low notes start at the left of the window, high notes at the right.
                    ripples.append(SIMD4(0.08 + 0.84 * position(onsets[slot].note),
                                         Float(now - onsets[slot].time), 1, 0))
                } else {
                    ripples.append(.zero)
                }
            }
        }

        // Stays periodic when wrapped, because the shader only uses whole multiples of the phase.
        phase += dt * Self.driftPerSecond * (1 + totalEnergy * 3)
        if phase > .pi * 2 { phase -= .pi * 2 }
        let base = NSColor(Theme.ink).usingColorSpace(.sRGB) ?? .black
        return [SIMD4(phase, aspect, 0, 0),
                SIMD4(Float(base.redComponent), Float(base.greenComponent), Float(base.blueComponent), 1)]
            + colors + params + ripples
    }
}
