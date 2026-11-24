import AVFoundation
import os

enum InternalSound: String, CaseIterable, Identifiable, Codable {
    case profile = "Profile preview", keys = "Soft keys", bass = "Warm bass", pluck = "Pluck", pad = "Soft pad"
    case chipLead = "Chip pulse", chipBass = "Chip triangle", chipPluck = "Digital pluck"
    case consoleBass = "console bass", velvetPulse = "velvet pulse", fmBell = "fm glass bell"
    case marimba = "pixel marimba", choir = "cloud choir"
    case kick = "Kick", snare = "Noise snare", hat = "Closed hat", openHat = "Open hat"
    case clap = "Noise clap", shaker = "Noise shaker", tom = "Tom", noise = "Filtered noise", pinkNoise = "Pink noise", brownNoise = "Brown noise"
    var id: Self { self }
    var percussion: Bool { [.kick, .snare, .hat, .openHat, .clap, .shaker, .tom].contains(self) }
}

struct InternalSettings: Codable {
    var sound = InternalSound.profile
    var tone = 0.45
    var attack = 0.03
    var decay = 0.35
    var release = 0.2
    var level = 0.55
    var noiseMix = 0.5
    var duty = 0.5
}

/// A small sound for each track profile. It previews notes and rhythm, not the hardware's tone.
struct PreviewPatch {
    enum Wave { case saw, square, bell, sine, triangle, digital, pad, consoleBass, velvetPulse, fmBell, marimba, choir, kick, snare, hat, clap, shaker, tom, noise, pink, brown }
    var wave: Wave
    var attack: Double // Seconds to full level.
    var decay: Double // Seconds to fall 60 dB toward `sustain`.
    var sustain: Double
    var release: Double // Seconds to fall 60 dB.
    var cutoff: Double // Hz.
    var level: Double
    var noiseMix = 0.5
    var duty = 0.5
    var percussion: Bool { [.kick, .snare, .hat, .clap, .shaker, .tom].contains(wave) }

    static func forProfile(_ profile: Profile) -> PreviewPatch {
        switch profile {
        case .matriarch, .software:
            PreviewPatch(wave: .saw, attack: 0.006, decay: 0.5, sustain: 0.55, release: 0.25,
                         cutoff: 2400, level: 0.22)
        case .sirin:
            PreviewPatch(wave: .square, attack: 0.003, decay: 0.25, sustain: 0.5, release: 0.12,
                         cutoff: 900, level: 0.3)
        case .phase8:
            PreviewPatch(wave: .bell, attack: 0.001, decay: 1.2, sustain: 0, release: 1.2,
                         cutoff: 6000, level: 0.3)
        }
    }
    static func internalPatch(_ settings: InternalSettings, profile: Profile) -> PreviewPatch {
        if settings.sound == .profile { return .forProfile(profile) }
        let wave: Wave
        switch settings.sound {
        case .profile, .pluck: wave = .bell
        case .chipLead: wave = .square
        case .chipBass: wave = .triangle
        case .chipPluck: wave = .digital
        case .consoleBass: wave = .consoleBass
        case .velvetPulse: wave = .velvetPulse
        case .fmBell: wave = .fmBell
        case .marimba: wave = .marimba
        case .choir: wave = .choir
        case .keys: wave = .sine
        case .bass: wave = .square
        case .pad: wave = .pad
        case .kick: wave = .kick
        case .snare: wave = .snare
        case .hat, .openHat: wave = .hat
        case .clap: wave = .clap
        case .shaker: wave = .shaker
        case .tom: wave = .tom
        case .noise: wave = .noise
        case .pinkNoise: wave = .pink
        case .brownNoise: wave = .brown
        }
        let drum = settings.sound.percussion
        let decay = settings.sound == .hat ? 0.04 + settings.decay * 0.25
            : settings.sound == .openHat ? 0.3 + settings.decay * 2 : 0.1 + settings.decay * 2
        return PreviewPatch(wave: wave, attack: drum ? 0.001 : 0.002 + settings.attack * (settings.sound == .pad || settings.sound == .choir || settings.sound == .noise || settings.sound == .pinkNoise || settings.sound == .brownNoise ? 8 : 1.2),
                            decay: decay, sustain: drum || settings.sound == .pluck || settings.sound == .chipPluck || settings.sound == .fmBell || settings.sound == .marimba ? 0 : 0.55,
                            release: drum ? 0.1 : 0.03 + settings.release * (settings.sound == .pad || settings.sound == .choir || settings.sound == .noise || settings.sound == .pinkNoise || settings.sound == .brownNoise ? 12 : 1.8),
                            cutoff: 100 * pow(160, settings.tone), level: settings.level * 0.4,
                            noiseMix: settings.noiseMix, duty: (settings.sound == .chipLead || settings.sound == .velvetPulse) ? 0.1 + settings.duty * 0.8 : 0.5)
    }

}

/// What the main thread wants one channel to do. Only the latest state matters because each
/// channel is monophonic, so the audio thread can never fall behind a queue or miss a release.
private struct ChannelControl {
    var patch = PreviewPatch.forProfile(.matriarch)
    var frequency = 440.0
    var velocity = 1.0
    var gate = false
    var kill = false // All Sound Off; cleared by the next note.
    var noteSerial: UInt32 = 0
}

/// Audio-thread oscillator, filter, and envelope.
private struct SynthVoice {
    enum Stage { case idle, attack, decay, release }
    private static let silence = 0.0001
    private static let minus60dB = 6.9078 // ln(1000)
    private static let killTime = 0.005

    private(set) var stage = Stage.idle
    var noteSerial: UInt32 = 0
    private var level = 0.0
    private var phase = 0.0
    private var partialPhase = 0.0
    private var step = 0.0
    private var low1 = 0.0
    private var low2 = 0.0
    private var filter = 1.0
    private var wave = PreviewPatch.Wave.saw
    private var gain = 0.0
    private var sustain = 0.0
    private var attackStep = 1.0
    private var decayMultiplier = 0.0
    private var releaseMultiplier = 0.0
    private var age = 0.0
    private var sampleRate = 48000.0
    private var noiseState: UInt64 = 42
    private var previousNoise = 0.0
    private var pink1 = 0.0, pink2 = 0.0, pink3 = 0.0, brown = 0.0
    private var noiseMix = 0.5
    private var duty = 0.5
    private var targetGain = 0.0
    private var targetFilter = 1.0

    private static func multiplier(_ seconds: Double, _ sampleRate: Double) -> Double {
        exp(-minus60dB / (seconds * sampleRate))
    }

    /// Starts from the current level and keeps the phase running, so repeated notes don't click.
    mutating func trigger(_ control: ChannelControl, sampleRate: Double) {
        let patch = control.patch
        self.sampleRate = sampleRate
        age = 0
        let frequency: Double
        switch patch.wave {
        case .kick: frequency = 52
        case .snare: frequency = 180
        case .tom: frequency = 110
        default: frequency = control.frequency
        }
        step = min(0.45, frequency / sampleRate)
        wave = patch.wave
        gain = patch.level * control.velocity
        targetGain = gain
        noiseMix = patch.noiseMix
        duty = patch.duty
        sustain = patch.sustain
        attackStep = 1 / (patch.attack * sampleRate)
        decayMultiplier = Self.multiplier(patch.decay, sampleRate)
        releaseMultiplier = Self.multiplier(patch.release, sampleRate)
        filter = 1 - exp(-2 * .pi * min(patch.cutoff, sampleRate * 0.45) / sampleRate)
        targetFilter = filter
        stage = .attack
    }

    mutating func adjust(_ control: ChannelControl, sampleRate: Double) {
        targetGain = control.patch.level * control.velocity
        targetFilter = 1 - exp(-2 * .pi * min(control.patch.cutoff, sampleRate * 0.45) / sampleRate)
        noiseMix = control.patch.noiseMix
        duty = control.patch.duty
        decayMultiplier = Self.multiplier(control.patch.decay, sampleRate)
        releaseMultiplier = Self.multiplier(control.patch.release, sampleRate)
    }

    mutating func release() {
        if stage == .attack || stage == .decay { stage = .release }
    }

    mutating func kill(sampleRate: Double) {
        guard stage != .idle else { return }
        releaseMultiplier = Self.multiplier(Self.killTime, sampleRate)
        stage = .release
    }

    /// Band-limits the jump in a saw or square so high notes don't alias harshly.
    private func blep(_ t: Double) -> Double {
        if t < step {
            let x = t / step
            return x + x - x * x - 1
        }
        if t > 1 - step {
            let x = (t - 1) / step
            return x * x + x + x + 1
        }
        return 0
    }

    private mutating func oscillator() -> Double {
        noiseState = noiseState &* 6364136223846793005 &+ 1442695040888963407
        let noise = Double(noiseState >> 32) / Double(UInt32.max) * 2 - 1
        let bright = (noise - previousNoise) * 0.5
        previousNoise = noise
        age += 1 / sampleRate
        let sample: Double
        switch wave {
        case .consoleBass:
            let triangle = 1 - 4 * abs(phase - 0.5)
            sample = 0.75 * (triangle * 15).rounded() / 15 + 0.2 * sin(2 * .pi * partialPhase)
            partialPhase = (partialPhase + step * 0.5).truncatingRemainder(dividingBy:1)
        case .velvetPulse:
            let half = (phase + 1 - duty).truncatingRemainder(dividingBy:1)
            sample = 0.55 * ((phase < duty ? 1 : -1) + blep(phase) - blep(half)) + 0.3 * sin(2 * .pi * phase)
        case .fmBell:
            let index = step < 0.04 ? 1.6 * exp(-age * 6) : 0
            sample = sin(2 * .pi * phase + index * sin(2 * .pi * partialPhase))
            partialPhase = (partialPhase + step * 2).truncatingRemainder(dividingBy:1)
        case .marimba:
            sample = sin(2 * .pi * phase) + (step * 4 < 0.45 ? 0.45 * exp(-age * 22) * sin(8 * .pi * phase) : 0)
        case .choir:
            let breath = 0.75 + 0.12 * sin(age * 2 * .pi * 0.7)
            sample = breath * (0.55 * sin(2 * .pi * phase) + 0.3 * sin(2 * .pi * partialPhase)
                + (step * 3 < 0.45 ? 0.12 * sin(6 * .pi * phase) : 0))
            partialPhase = (partialPhase + step * 1.003).truncatingRemainder(dividingBy:1)
        case .triangle: sample = 1 - 4 * abs(phase - 0.5)
        case .digital: sample = (sin(2 * .pi * phase) * 15).rounded() / 15
        case .sine:
            sample = sin(2 * .pi * phase) + 0.15 * sin(4 * .pi * phase)
        case .pad:
            sample = (sin(2 * .pi * phase) + 0.4 * sin(2 * .pi * partialPhase)) * 0.7
            partialPhase = (partialPhase + step * 1.004).truncatingRemainder(dividingBy: 1)
        case .kick:
            sample = sin(2 * .pi * phase) + noise * noiseMix * exp(-age * 160)
        case .tom:
            sample = sin(2 * .pi * phase) + 0.2 * sin(3.18 * .pi * phase) + noise * noiseMix * exp(-age * 55)
        case .snare:
            sample = sin(2 * .pi * phase) * (1 - noiseMix) + bright * (0.3 + noiseMix) * 1.5
        case .hat, .shaker:
            sample = bright * (0.5 + noiseMix) * (wave == .shaker ? 0.7 : 1)
        case .clap:
            let pulses = age < 0.036 ? (sin(age * 2 * .pi * 85) > 0 ? 1.0 : 0.15) : exp(-(age - 0.036) * 12)
            sample = bright * pulses * (0.5 + noiseMix) * 1.6
        case .noise:
            sample = noise * (0.3 + noiseMix)
        case .pink:
            pink1 = 0.99765*pink1 + noise*0.099046
            pink2 = 0.963*pink2 + noise*0.2965164
            pink3 = 0.57*pink3 + noise*1.0526913
            sample = (pink1+pink2+pink3+noise*0.1848)*0.12*(0.3+noiseMix)
        case .brown:
            brown = (brown + noise*0.02)/1.02
            sample = brown*3.5*(0.3+noiseMix)

        case .saw:
            sample = 2 * phase - 1 - blep(phase)
        case .square:
            let half = (phase + 1 - duty).truncatingRemainder(dividingBy: 1)
            sample = (phase < duty ? 1 : -1) + blep(phase) - blep(half)
        case .bell:
            // An inharmonic partial is what makes a sine sound struck rather than held.
            sample = sin(2 * .pi * phase) + 0.25 * sin(2 * .pi * partialPhase)
            partialPhase = (partialPhase + step * 2.76).truncatingRemainder(dividingBy: 1)
        }
        let sweep = wave == .kick ? 1 + 3 * exp(-age * 45) : wave == .tom ? 1 + 0.8 * exp(-age * 28) : 1
        phase = (phase + step * sweep).truncatingRemainder(dividingBy: 1)
        return sample
    }

    private mutating func envelope() {
        switch stage {
        case .idle:
            break
        case .attack:
            level += attackStep
            if level >= 1 {
                level = 1
                stage = .decay
            }
        case .decay:
            level = sustain + (level - sustain) * decayMultiplier
            if sustain == 0, level < Self.silence { stop() }
        case .release:
            level *= releaseMultiplier
            if level < Self.silence { stop() }
        }
    }

    private mutating func stop() {
        level = 0
        stage = .idle
    }

    mutating func nextSample() -> Double {
        envelope()
        gain += (targetGain - gain) * 0.002
        filter += (targetFilter - filter) * 0.002
        let raw = oscillator()
        low1 += (raw - low1) * filter
        low2 += (low1 - low2) * filter
        return low2 * level * gain
    }
}

/// The synth without any audio device, so tests can render it directly.
/// `configure` and `receive` run on one control thread; `render` runs on the audio thread.
final class PreviewCore {
    private static let channels = 64
    let sampleRate: Double
    private let controlLock = NSRecursiveLock()
    private let lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
    private let shared = UnsafeMutablePointer<ChannelControl>.allocate(capacity: PreviewCore.channels)
    private let snapshot = UnsafeMutablePointer<ChannelControl>.allocate(capacity: PreviewCore.channels)
    private let voices = UnsafeMutablePointer<SynthVoice>.allocate(capacity: PreviewCore.channels)
    private var noteMaps = [[Int: Int]](repeating: [:], count: PreviewCore.channels)
    private var heldNotes = [Int?](repeating: nil, count: PreviewCore.channels)
    private var effects = AtmosphereEffects()
    private var effectsSnapshot = AtmosphereEffects()
    private var fade = 1.0, fadeSnapshot = 1.0
    private var resetEffects: UInt64 = 0, observedReset: UInt64 = 0
    private let atmosphere: AtmosphereDSP
    private let atmosphereRight: AtmosphereDSP
    private let mixDSP: [TrackMixDSP]
    private let mixes = UnsafeMutablePointer<TrackMix>.allocate(capacity:16)
    private let mixSnapshot = UnsafeMutablePointer<TrackMix>.allocate(capacity:16)
    private let mixReset = UnsafeMutablePointer<UInt64>.allocate(capacity:16)
    private let mixObserved = UnsafeMutablePointer<UInt64>.allocate(capacity:16)
    func resetMix(channel:UInt8) {
        os_unfair_lock_lock(lock)
        let i=Int(channel & 15);mixReset[i] &+= 1;mixes[i]=TrackMix();mixes[i].level=0
        os_unfair_lock_unlock(lock)
    }
    func setMix(channel:UInt8, mix:TrackMix) {
        os_unfair_lock_lock(lock);mixes[Int(channel & 15)]=mix;os_unfair_lock_unlock(lock)
    }
    func setEffects(_ settings: AtmosphereEffects, fade: Double = 1) {
        os_unfair_lock_lock(lock)
        if effects.enabled && !settings.enabled { resetEffects &+= 1 }
        effects=settings;self.fade=unit(fade)
        os_unfair_lock_unlock(lock)
    }
    func clearEffects() {
        os_unfair_lock_lock(lock);resetEffects &+= 1;os_unfair_lock_unlock(lock)
    }
    private var nextSlots = [Int](repeating: 0, count: 16)

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        atmosphere = AtmosphereDSP(sampleRate:sampleRate)
        atmosphereRight = AtmosphereDSP(sampleRate:sampleRate)
        mixDSP=(0..<16).map { _ in TrackMixDSP(rate:sampleRate) }
        mixes.initialize(repeating:TrackMix(),count:16);mixSnapshot.initialize(repeating:TrackMix(),count:16)
        mixReset.initialize(repeating:0,count:16);mixObserved.initialize(repeating:0,count:16)
        lock.initialize(to: os_unfair_lock())
        shared.initialize(repeating: ChannelControl(), count: Self.channels)
        snapshot.initialize(repeating: ChannelControl(), count: Self.channels)
        voices.initialize(repeating: SynthVoice(), count: Self.channels)
    }

    deinit {
        lock.deallocate()
        shared.deallocate()
        snapshot.deallocate()
        voices.deallocate();mixes.deallocate();mixSnapshot.deallocate();mixReset.deallocate();mixObserved.deallocate()
    }

    /// Phase8 notes trigger resonator slots rather than pitches, so the preview plays the
    /// eight slots through the session's key and scale, starting at middle C plus the root.
    static func slotPitches(root: Int, scale: Scale) -> [Int] {
        let degrees = scale.degrees
        return (0..<8).map { 60 + root + 12 * ($0 / degrees.count) + degrees[$0 % degrees.count] }
    }

    func configure(channel: UInt8, profile: Profile, notes: [Int], root: Int, scale: Scale) {
        controlLock.lock(); defer { controlLock.unlock() }
        let index = Int(channel & 0x0F)
        noteMaps[index] = profile == .phase8
            ? Dictionary(uniqueKeysWithValues: zip(notes, Self.slotPitches(root: root, scale: scale)))
            : [:]
        for slot in 0..<4 { update(index * 4 + slot) { $0.patch = .forProfile(profile) } }
    }

    func setSound(channel: UInt8, settings: InternalSettings, profile: Profile) {
        controlLock.lock(); defer { controlLock.unlock() }
        for slot in 0..<4 { update(Int(channel & 0x0F) * 4 + slot) { $0.patch = .internalPatch(settings, profile: profile) } }
    }

    /// Accepts the same bytes as a hardware route, including Note On with velocity 0 as a release.
    func receive(_ bytes: [UInt8]) {
        controlLock.lock(); defer { controlLock.unlock() }
        guard bytes.count == 3 else { return }
        let index = Int(bytes[0] & 0x0F)
        let data = Int(bytes[1])
        let slots = (index * 4)..<(index * 4 + 4)
        switch bytes[0] & 0xF0 {
        case 0x90 where bytes[2] > 0:
            let slot = slots.first(where: { heldNotes[$0] == data }) ?? slots.first(where: { heldNotes[$0] == nil }) ?? (index * 4 + nextSlots[index])
            nextSlots[index] = (slot - index * 4 + 1) % 4
            heldNotes[slot] = data
            let pitch = Double(noteMaps[index][data] ?? data)
            update(slot) { control in
                control.velocity = Double(bytes[2]) / 127
                control.frequency = 440 * pow(2, (pitch - 69) / 12)
                control.gate = true
                control.kill = false
                control.noteSerial &+= 1
            }
        case 0x80, 0x90:
            for slot in slots where heldNotes[slot] == data {
                heldNotes[slot] = nil
                update(slot) { if !$0.patch.percussion { $0.gate = false } }
            }
        case 0xB0 where data == 123: // All Notes Off
            for slot in slots { heldNotes[slot] = nil; update(slot) { $0.gate = false } }
        case 0xB0 where data == 120: // All Sound Off
            for slot in slots {
                heldNotes[slot] = nil
                update(slot) { control in control.gate = false; control.kill = true }
            }
        default:
            break
        }
    }

    private func update(_ index: Int, _ change: (inout ChannelControl) -> Void) {
        os_unfair_lock_lock(lock)
        change(&shared[index])
        os_unfair_lock_unlock(lock)
    }

    /// Real-time safe: no allocation, and it never waits for the main thread. If the lock is
    /// busy, this buffer keeps the previous state and the next buffer picks up the change.
    func render(_ output: UnsafeMutablePointer<Float>, frames: Int, right: UnsafeMutablePointer<Float>? = nil) {
        if os_unfair_lock_trylock(lock) {
            snapshot.update(from: shared, count: Self.channels)
            effectsSnapshot=effects;fadeSnapshot=fade
            mixSnapshot.update(from:mixes,count:16)
            for i in 0..<16 where mixReset[i] != mixObserved[i] {mixDSP[i].clear();mixObserved[i]=mixReset[i]}
            if observedReset != resetEffects { atmosphere.clear();atmosphereRight.clear();for dsp in mixDSP {dsp.clear()};observedReset=resetEffects }
            os_unfair_lock_unlock(lock)
        }
        output.update(repeating: 0, count: frames)
        for index in 0..<Self.channels {
            if voices[index].noteSerial != snapshot[index].noteSerial {
                voices[index].noteSerial = snapshot[index].noteSerial
                voices[index].trigger(snapshot[index], sampleRate: sampleRate)
            }
            voices[index].adjust(snapshot[index], sampleRate: sampleRate)
            if snapshot[index].kill {
                voices[index].kill(sampleRate: sampleRate)
            } else if !snapshot[index].gate {
                voices[index].release()
            }
        }
        for frame in 0..<frames {
            var left=0.0, r=0.0
            for track in 0..<16 {
                var dry=0.0
                for slot in 0..<4 where voices[track*4+slot].stage != .idle { dry+=voices[track*4+slot].nextSample() }
                let mix=mixSnapshot[track]
                let x=mixDSP[track].sample(dry,mix:mix)
                left+=x*cos(mix.pan*Double.pi/2);r+=x*sin(mix.pan*Double.pi/2)
            }
            if let right {
                output[frame]=Float(atmosphere.sample(tanh(left),settings:effectsSnapshot,fade:fadeSnapshot))
                right[frame]=Float(atmosphereRight.sample(tanh(r),settings:effectsSnapshot,fade:fadeSnapshot))
            } else {
                output[frame]=Float(atmosphere.sample(tanh((left+r)*0.70710678),settings:effectsSnapshot,fade:fadeSnapshot))
            }
        }
    }
}

/// Plays `PreviewCore` through the default audio output. Use from the main thread.
final class PreviewSynth {
    /// The reserved output ID. Real Core MIDI endpoints are never this value, and 0 means no output.
    static let endpoint = UInt32.max
    private static let tailSeconds = 2.0

    private let core: PreviewCore

    init(core: PreviewCore = PreviewCore(sampleRate: 48000)) {
        self.core = core
    }
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var pendingSleep: DispatchWorkItem?
    /// True when the audio output stopped and could not be restarted.
    private(set) var failed = false

    func configure(channel: UInt8, profile: Profile, notes: [Int], root: Int, scale: Scale) {
        core.configure(channel: channel, profile: profile, notes: notes, root: root, scale: scale)
    }

    func setSound(channel: UInt8, settings: InternalSettings, profile: Profile) {
        core.setSound(channel: channel, settings: settings, profile: profile)
    }

    func setEffects(_ effects: AtmosphereEffects, fade: Double = 1) { core.setEffects(effects,fade:fade) }
    func clearEffects() { core.clearEffects() }
    func setMix(channel:UInt8,mix:TrackMix) {core.setMix(channel:channel,mix:mix)}
    func resetMix(channel:UInt8) {core.resetMix(channel:channel)}

    func send(_ bytes: [UInt8]) -> Bool {
        core.receive(bytes)
        return true // Failure is reported through `failed`, so cleanup always succeeds.
    }

    func start() -> Bool {
        pendingSleep?.cancel()
        pendingSleep = nil
        if engine?.isRunning == true { return true }
        teardown()
        let engine = AVAudioEngine()
        // Connecting to an output with no device raises an exception instead of returning an error.
        guard engine.outputNode.outputFormat(forBus: 0).sampleRate > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: core.sampleRate, channels: 2)
        else {
            failed = true
            return false
        }
        let source = AVAudioSourceNode(format: format) { [core] _, _, frames, buffers in
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            if let output = list[0].mData?.assumingMemoryBound(to: Float.self) {
                core.render(output, frames: Int(frames), right: list.count > 1 ? list[1].mData?.assumingMemoryBound(to:Float.self) : nil)
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
        } catch {
            failed = true
            return false
        }
        self.engine = engine
        failed = false
        // The engine stops itself when the output changes, such as unplugging headphones.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.teardown()
            _ = self?.start()
        }
        return true
    }

    /// Lets release tails ring out, then gives the audio device back.
    func sleepSoon() {
        guard engine != nil else { return }
        pendingSleep?.cancel()
        let sleep = DispatchWorkItem { [weak self] in self?.teardown() }
        pendingSleep = sleep
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.tailSeconds, execute: sleep)
    }

    private func teardown() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.stop()
        engine = nil
    }
}
