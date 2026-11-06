import Foundation

struct TrackMix: Codable, Equatable {
    var level = 1.0, pan = 0.5
    var solo = false
    var lowpass = 1.0, highpass = 0.0, drive = 0.0
    var reverb = 0.0, delay = 0.0
    var flange = 0.0, flangeRate = 0.25, flangeDepth = 0.5
    var crush = 0.0, bits = 1.0, reduction = 0.0
    var granular = 0.0, grainSize = 0.35, grainDensity = 0.5, grainPitch = 0.5, grainSpread = 0.1, grainPosition = 0.5
    var freeze = false
    var values: [Double] { [level,pan,lowpass,highpass,drive,reverb,delay,flange,flangeRate,flangeDepth,crush,bits,reduction,granular,grainSize,grainDensity,grainPitch,grainSpread,grainPosition] }
    mutating func modulate(_ kind: MotionTargetKind, value: Double) {
        let v=unit(value)
        switch kind {
        case .mixLevel:level=v;case .pan:pan=v;case .lowpass:lowpass=v;case .highpass:highpass=v;case .drive:drive=v
        case .reverb:reverb=v;case .delay:delay=v;case .flange:flange=v;case .crush:crush=v
        case .granular:granular=v;case .grainSize:grainSize=v;case .grainPitch:grainPitch=v;case .grainPosition:grainPosition=v
        default:break
        }
    }
}

/// A bounded eight-grain live buffer. No microphone, files or audio-thread allocation.
final class GrainCloud {
    struct Grain { var position=0.0, speed=1.0;var age=0, length=1;var active=false }
    private let buffer: UnsafeMutablePointer<Double>
    private let marks: UnsafeMutablePointer<UInt64>
    private let grains: UnsafeMutablePointer<Grain>
    private let count: Int
    private let rate: Double
    private var cursor=0, untilNext=0, slot=0
    private var epoch: UInt64=1
    private var rng=PhraseRandom(state:0x475241494E)
    init(rate:Double) {
        self.rate=rate;count=Int(rate*2)
        buffer = .allocate(capacity:count);buffer.initialize(repeating:0,count:count)
        marks = .allocate(capacity:count);marks.initialize(repeating:0,count:count)
        grains = .allocate(capacity:8);grains.initialize(repeating:Grain(),count:8)
    }
    deinit {buffer.deallocate();marks.deallocate();grains.deallocate()}
    func clear() {epoch &+= 1;for i in 0..<8 { grains[i].active=false };untilNext=0}
    func sample(_ input:Double, mix:TrackMix) -> Double {
        if !mix.freeze {buffer[cursor]=input;marks[cursor]=epoch;cursor=(cursor+1)%count}
        guard mix.granular > 0 else { for i in 0..<8 {grains[i].active=false};return input }
        let length=Int(rate*(0.02+mix.grainSize*0.38))
        if untilNext <= 0 {
            let spread=(Double(rng.next()%10001)/5000-1)*mix.grainSpread
            let pitch=(mix.grainPitch-0.5)*24+spread*12
            let behind=Double(length*2)+mix.grainPosition*Double(max(1,count-length*3))
            grains[slot]=Grain(position:Double(cursor)-behind,speed:pow(2,pitch/12),age:0,length:length,active:true)
            slot=(slot+1)%8;untilNext=max(1,Int(Double(length)/(1+mix.grainDensity*5)))
        }
        untilNext-=1
        var total=0.0,weight=0.0
        for i in 0..<8 where grains[i].active {
            let g=grains[i];let position=g.position.truncatingRemainder(dividingBy:Double(count))
            let p=position < 0 ? position+Double(count) : position
            let a=Int(p), b=(a+1)%count, fraction=p-Double(a)
            let x=marks[a] == epoch ? buffer[a] : 0, y=marks[b] == epoch ? buffer[b] : 0
            let w=0.5-0.5*cos(2*Double.pi*Double(g.age)/Double(g.length))
            total+=(x+(y-x)*fraction)*w;weight+=w
            grains[i].position+=g.speed;grains[i].age+=1
            if grains[i].age >= g.length {grains[i].active=false}
        }
        return input*(1-mix.granular)+total/max(1,weight)*mix.granular
    }
}
final class TrackMixDSP {
    private let rate:Double
    private let space:AtmosphereDSP
    private let grains:GrainCloud
    private let flangeBuffer:UnsafeMutablePointer<Double>
    private let flangeCount:Int
    private var cursor=0, phase=0.0, lp=0.0, hp=0.0, held=0.0, holdCounter=0
    private var gain=1.0, cutoff=1.0, high=0.0
    private var remaining=0
    init(rate:Double) {
        self.rate=rate;space=AtmosphereDSP(sampleRate:rate);grains=GrainCloud(rate:rate)
        flangeCount=Int(rate*0.015)+2;flangeBuffer = .allocate(capacity:flangeCount)
        flangeBuffer.initialize(repeating:0,count:flangeCount)
    }
    deinit {flangeBuffer.deallocate()}
    func clear() {remaining=0;space.clear();grains.clear();flangeBuffer.update(repeating:0,count:flangeCount);lp=0;hp=0;held=0;holdCounter=0}
    func sample(_ input:Double, mix m:TrackMix) -> Double {
        if abs(input)>1e-12 {remaining=Int(rate*3)}
        guard remaining>0 || m.freeze else {gain=m.level;return 0}
        if remaining>0 {remaining-=1;if remaining==0 && !m.freeze {clear();return 0}}
        gain+=(m.level-gain)*0.002;cutoff+=(m.lowpass-cutoff)*0.002;high+=(m.highpass-high)*0.002
        var x=grains.sample(input,mix:m)
        let lf=80*pow(220,cutoff), hf=20*pow(400,high)
        lp+=(x-lp)*(1-exp(-2*Double.pi*lf/rate));x=lp
        hp+=(x-hp)*(1-exp(-2*Double.pi*hf/rate));if high > 0.001 {x-=hp}
        if m.drive > 0 {x=tanh(x*(1+m.drive*12))/(1+m.drive*2)}
        phase=(phase+(0.05+m.flangeRate*2)/rate).truncatingRemainder(dividingBy:1)
        flangeBuffer[cursor]=x
        let delay=rate*(0.001+0.005*m.flangeDepth*(1+sin(phase*2*Double.pi)))
        let pos=(Double(cursor)-delay+Double(flangeCount)).truncatingRemainder(dividingBy:Double(flangeCount))
        let a=Int(pos),b=(a+1)%flangeCount
        let delayed=flangeBuffer[a]+(flangeBuffer[b]-flangeBuffer[a])*(pos-Double(a))
        cursor=(cursor+1)%flangeCount;x=x*(1-m.flange*0.5)+delayed*m.flange*0.5
        if holdCounter <= 0 {
            let steps=pow(2,2+m.bits*14)
            held=(max(-1,min(1,x))*steps).rounded()/steps
            holdCounter=1+Int(m.reduction*63)
        }
        holdCounter-=1;x=x*(1-m.crush)+held*m.crush
        var fx=AtmosphereEffects();fx.enabled=m.reverb > 0 || m.delay > 0;fx.reverb=m.reverb;fx.delay=m.delay;fx.chorus=0;fx.level=1
        return space.sample(x,settings:fx,fade:1)*gain
    }
}