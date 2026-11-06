import Foundation

struct AtmosphereEffects: Codable, Equatable {
    var masterVolume: Double? = nil
    var enabled = false
    var reverb = 0.3
    var delay = 0.15
    var delaySeconds = 0.6
    var feedback = 0.35
    var damping = 0.65
    var chorus = 0.1
    var level = 0.75
}

/// Fixed buffers allocated before rendering. A generation counter clears tails on
/// Stop/Panic without locking or allocating on the audio callback.
final class AtmosphereDSP {
    private let rate: Double
    private var echo: UnsafeMutablePointer<Double>
    private var echoMarks: UnsafeMutablePointer<UInt64>
    private var room: UnsafeMutablePointer<Double>
    private var roomMarks: UnsafeMutablePointer<UInt64>
    private let capacity: Int
    private let roomDelays = [0.071,0.089,0.113,0.149]
    private var cursor = 0
    private var epoch: UInt64 = 1
    private var phase = 0.0
    private var low = 0.0
    private var gain = 1.0
    init(sampleRate: Double) {
        rate=sampleRate;capacity=Int(sampleRate*2.1)+1
        echo = .allocate(capacity:capacity);room = .allocate(capacity:capacity)
        echoMarks = .allocate(capacity:capacity);roomMarks = .allocate(capacity:capacity)
        echo.initialize(repeating:0,count:capacity);room.initialize(repeating:0,count:capacity)
        echoMarks.initialize(repeating:0,count:capacity);roomMarks.initialize(repeating:0,count:capacity)
    }
    deinit { echo.deallocate();room.deallocate();echoMarks.deallocate();roomMarks.deallocate() }
    func clear() { epoch &+= 1;low=0 }
    private func at(_ seconds: Double) -> Int { (cursor - min(capacity-1,max(1,Int(seconds*rate))) + capacity)%capacity }
    func sample(_ input: Double, settings s: AtmosphereEffects, fade: Double) -> Double {
        let target=unit(fade)*unit(s.masterVolume ?? 1)*(s.enabled ? s.level : 1)
        gain += (target-gain)*0.002
        guard s.enabled else { return input*gain }
        let e=at(s.delaySeconds)
        let delayed=echoMarks[e] == epoch ? echo[e] : 0
        low += (delayed-low)*(0.01+(1-s.damping)*0.4)
        echo[cursor]=tanh(input+low*min(0.8,s.feedback));echoMarks[cursor]=epoch
        var reverberation=0.0
        for delay in roomDelays {
            let index=at(delay);if roomMarks[index] == epoch { reverberation += room[index]*0.25 }
        }
        room[cursor]=tanh(input*0.5+reverberation*0.77);roomMarks[cursor]=epoch
        phase=(phase+0.18/rate).truncatingRemainder(dividingBy:1)
        let c=at(0.012+0.004*sin(phase*2*Double.pi))
        let chorus=echoMarks[c] == epoch ? echo[c] : 0
        cursor=(cursor+1)%capacity
        return tanh(input+low*s.delay+reverberation*s.reverb+chorus*s.chorus*0.3)*gain
    }
}
