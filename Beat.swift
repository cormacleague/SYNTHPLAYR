import Foundation

enum BeatPreset: String, CaseIterable, Identifiable, Codable {
    case dembow = "Reggaeton / dembow", trap = "Trap / triplet rolls"
    case son32 = "Son clave 3–2", son23 = "Son clave 2–3", tresillo = "Tresillo"
    case backbeat = "Backbeat", four = "Four on the floor"
    var id: Self { self }
    var ticks: Int { self == .trap ? 12 : 4 }
    var bars: Int { self == .son32 || self == .son23 ? 2 : 1 }
    var suggestedTempo: Double { self == .trap ? 140 : self == .four ? 120 : 96 }
    var detail: String {
        switch self {
        case .dembow: return "A simplified dembow drum arrangement: quarter-note kick and syncopated snare."
        case .trap: return "Half-time snare, straight eighth hats and a final-beat sixteenth-triplet roll. Swing is bypassed for this mixed grid."
        case .son32, .son23: return "Two-bar son clave on the snare/clap role; supporting parts are simplified interpretations, not a complete son ensemble."
        case .tresillo: return "The 3–3–2 cell across one bar; supporting drum parts are a starting arrangement."
        default: return "A simple editable starting groove, coordinated across assigned rhythm roles."
        }
    }
    func hits(_ role: BeatRole) -> [Int] {
        switch self {
        case .dembow:
            switch role { case .kick: return [0,4,8,12];case .snare:return [3,6,11,14];case .hats:return Array(stride(from:0,to:16,by:2));default:return [0,6,12] }
        case .trap:
            switch role { case .kick:return [0,21,36];case .snare:return [24];case .hats:return [0,6,12,18,24,30,36,38,40,42,44,46];default:return [0,21,36] }
        case .son32, .son23:
            let clave = self == .son32 ? [0,6,12,20,24] : [4,8,16,22,28]
            switch role {case .snare:return clave;case .hats:return Array(stride(from:0,to:32,by:2));default:return [6,14,22,30]}
        case .tresillo:
            switch role {case .snare:return [4,12];case .hats:return Array(stride(from:0,to:16,by:2));default:return [0,6,12]}
        case .backbeat:
            switch role {case .snare:return [4,12];case .hats:return Array(stride(from:0,to:16,by:2));default:return [0,8]}
        case .four:
            switch role {case .snare:return [4,12];case .hats:return [2,6,10,14];default:return [0,4,8,12]}
        }
    }
}
enum BeatRole: String, CaseIterable, Identifiable, Codable {
    case auto = "Auto", manual = "Manual", kick = "Kick", snare = "Snare / clave", hats = "Hats", bass = "Bass / pulse"
    var id: Self { self }
}
struct BeatSettings: Codable, Equatable {
    var enabled = false
    var preset = BeatPreset.dembow
    var probability = 1.0
    var swing = 0.0
    var roles: [UUID:BeatRole] = [:]
    func role(_ track: Track) -> BeatRole {
        if let role=roles[track.id], role != .auto { return role }
        guard track.usesPreview else { return .manual }
        switch track.internalSettings.sound {
        case .kick: return .kick
        case .snare, .clap: return .snare
        case .hat, .openHat, .shaker: return .hats
        default: return .manual
        }
    }
    func part(_ track: Track) -> EnsemblePart? {
        guard enabled, !track.locked, !track.noise.frozen else { return nil }
        let role=role(track);guard role != .manual else { return nil }
        let hits=Set(preset.hits(role))
        return EnsemblePart(role:.manual,mask:(0..<(preset.bars*4*preset.ticks)).map { hits.contains($0) }, intervalBeats:1/Double(preset.ticks))
    }
}
extension AlgorhythmSettings {
    var beatSettings: BeatSettings { get { beat ?? BeatSettings() } set { beat=newValue } }
}
extension Session {
    func rhythmPart(_ track: Track) -> EnsemblePart? {
        if let part=algorhythm.beatSettings.part(track) { return part }
        guard algorhythm.enabled, !track.locked, !track.noise.frozen, ensemble.parts[track.id]?.role != .manual else { return nil }
        return ensemble.parts[track.id]
    }
    func beatAdjusted(_ track: Track) -> Track {
        guard algorhythm.beatSettings.part(track) != nil else { return track }
        var t=track;t.density=algorhythm.beatSettings.probability;t.euclidean=false
        return t
    }
}

extension Track {
    var mix:TrackMix {get {mixer ?? TrackMix()} set {mixer=newValue}}
}

// The requested mask previews an essence while stopped. PlaybackDisplay supplies
// the latched mask during playback, so a queued style edit cannot mislabel its ring.
extension Track {
    var essenceMask: [Bool]? {
        guard let d=dance, d.family != .off else { return nil }
        return d.family.rhythm(d.style).map { $0 > 0 }
    }
}
