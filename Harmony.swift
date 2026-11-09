import Foundation

func pitchClass(_ value: Int) -> Int { (value % 12 + 12) % 12 }

enum ChordQuality: String, CaseIterable, Codable {
    case major, minor, diminished, augmented, sus2, sus4, major7, minor7, dominant7, halfDiminished7, diminished7
    var intervals: [Int] {
        switch self {
        case .major: [0,4,7]
        case .minor: [0,3,7]
        case .diminished: [0,3,6]
        case .augmented: [0,4,8]
        case .sus2: [0,2,7]
        case .sus4: [0,5,7]
        case .major7: [0,4,7,11]
        case .minor7: [0,3,7,10]
        case .dominant7: [0,4,7,10]
        case .halfDiminished7: [0,3,6,10]
        case .diminished7: [0,3,6,9]
        }
    }
}

struct Chord: Equatable {
    var root: Int
    var quality: ChordQuality
    var bass: Int? = nil
    var pitchClasses: [Int] { quality.intervals.map { pitchClass(root + $0) } }
    static func parse(_ text: String, key: Int, scale: Scale) throws -> Chord {
        let text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "♯", with: "#").replacingOccurrences(of: "♭", with: "b")
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count <= 2, let first = parts.first, !first.isEmpty else { throw HarmonyError.invalid(text) }
        let token = String(first)
        var root = 0, suffix = "", lowerRoman = false
        let letters = ["C":0,"D":2,"E":4,"F":5,"G":7,"A":9,"B":11]
        if let letter = token.first, let base = letters[String(letter)] {
            root = base; suffix = String(token.dropFirst())
            if suffix.first == "#" { root += 1; suffix.removeFirst() }
            else if suffix.first == "b" { root -= 1; suffix.removeFirst() }
        } else {
            var roman = token, accidental = 0
            if roman.first == "b" { accidental = -1; roman.removeFirst() }
            else if roman.first == "#" { accidental = 1; roman.removeFirst() }
            let prefix = String(roman.prefix { "ivIV".contains($0) })
            guard let degree = ["I":0,"II":1,"III":2,"IV":3,"V":4,"VI":5,"VII":6][prefix.uppercased()] else { throw HarmonyError.invalid(text) }
            let degrees = accidental == 0 && scale.degrees.count == 7 ? scale.degrees : Scale.major.degrees
            root = key + degrees[degree] + accidental
            suffix = String(roman.dropFirst(prefix.count))
            lowerRoman = prefix == prefix.lowercased()
        }
        let qualities: [String:ChordQuality] = ["": lowerRoman ? .minor : .major, "m":.minor,"min":.minor,
            "maj":.major,"dim":.diminished,"°":.diminished,"aug":.augmented,"+":.augmented,
            "sus2":.sus2,"sus4":.sus4,"sus":.sus4,"maj7":.major7,"M7":.major7,
            "m7":.minor7,"min7":.minor7,"7": lowerRoman ? .minor7 : .dominant7,
            "m7b5":.halfDiminished7,"ø7":.halfDiminished7,"dim7":.diminished7,"°7":.diminished7]
        guard let quality = qualities[suffix] else { throw HarmonyError.invalid(text) }
        var bass: Int? = nil
        if parts.count == 2 {
            let b = String(parts[1]); guard let letter = b.first, let base = letters[String(letter)], b.count <= 2 else { throw HarmonyError.invalid(text) }
            let tail = String(b.dropFirst()); guard ["", "#", "b"].contains(tail) else { throw HarmonyError.invalid(text) }
            bass = pitchClass(base + (tail == "#" ? 1 : tail == "b" ? -1 : 0))
        }
        return Chord(root: pitchClass(root), quality: quality, bass: bass)
    }
}

enum HarmonyError: LocalizedError {
    case invalid(String), file(String)
    var errorDescription: String? {
        switch self {
        case .invalid(let value): "Unrecognized chord: \(value). Try Em7, Cmaj7, D7, ii7 or V7."
        case .file(let value): value
        }
    }
}

enum HarmonyRole: String, CaseIterable, Identifiable, Codable {
    case independent = "independent", roots = "bass roots", tones = "favor chord tones", arpeggio = "arpeggio", chords = "chord voicing"
    var id: Self { self }
}
enum HarmonicUnit: String, CaseIterable, Identifiable, Codable {
    case beats, turns, manual
    var id: Self { self }
}
enum VoicingStyle: String, CaseIterable, Identifiable, Codable {
    case close, open, smooth
    var id: Self { self }
}
struct ProgressionStep: Identifiable, Codable, Equatable {
    var id = UUID()
    var symbol = "Em7"
    var duration = 2
    var inversion = 0
}
enum HarmonicStyle: String, CaseIterable, Codable { case functional, modal, plateau, drone }
struct HarmonySettings: Codable, Equatable {
    var harmonicStyle: HarmonicStyle? = nil
    var movement: Double? = nil
    var enabled = false
    var unit = HarmonicUnit.turns
    var loop = true
    var transpose = 0
    var style = VoicingStyle.smooth
    var cursor = 0
    var anchor = 0.0
    var steps = [ProgressionStep(symbol: "Em7"), ProgressionStep(symbol: "Cmaj7"), ProgressionStep(symbol: "Gmaj7"), ProgressionStep(symbol: "D7")]
    func index(at units: Double) -> Int {
        guard !steps.isEmpty else { return 0 }
        let first = min(max(0,cursor),steps.count - 1)
        guard unit != .manual else { return first }
        var remaining = max(0, units - anchor) * (0.125 + 0.875 * (movement ?? 1))
        if movement == 0 { return first }
        if loop { remaining = remaining.truncatingRemainder(dividingBy: Double(steps.reduce(0) { $0 + max(1,$1.duration) })) }
        for offset in 0..<steps.count {
            let index = loop ? (first + offset) % steps.count : min(first + offset, steps.count - 1)
            let length = Double(max(1, steps[index].duration))
            if remaining < length || (!loop && index == steps.count - 1) { return index }
            remaining -= length
        }
        return first
    }
    func plan(key: Int, scale: Scale) throws -> HarmonyPlan {
        guard !steps.isEmpty else { throw HarmonyError.file("Add at least one chord.") }
        let chords = try steps.map { step -> Chord in
            var chord = try Chord.parse(step.symbol, key: key, scale: scale)
            chord.root = pitchClass(chord.root + transpose)
            chord.bass = chord.bass.map { pitchClass($0 + transpose) }
            return chord
        }
        return HarmonyPlan(settings: self, chords: chords)
    }
}
struct HarmonyPlan {
    var settings: HarmonySettings
    var chords: [Chord]
    func index(_ time: MusicalClock) -> Int { settings.index(at: settings.unit == .turns ? Double(time.turns) : time.beats) }
}

/// Exhaustive, bounded four-note search. Enforces ascending notes (no voice crossing),
/// complete chord membership and an inversion/slash bass; minimizes motion or spacing.
enum Voicing {
    static func notes(_ chord: Chord, low: Int, high: Int, count: Int, inversion: Int,
                      style: VoicingStyle, previous: [Int]) -> [Int] {
        guard low <= high, low >= 0, high <= 127, count > 0 else { return [] }
        let pcs = chord.pitchClasses
        let bass = chord.bass ?? pcs[inversion % pcs.count]
        let permitted = Set(pcs + [bass])
        let middle = Double(low + high) / 2
        let all = (max(0,low)...min(127,high)).filter { permitted.contains($0 % 12) }
        let pool = all.count > 16 ? Array(all.sorted { abs(Double($0) - middle) < abs(Double($1) - middle) }.prefix(16)).sorted() : all
        if count == 1 { return pool.filter { $0 % 12 == bass }.prefix(1).map { $0 } }
        var best: [Int] = [], bestCost = Double.infinity
        let n = min(4,count)
        let center = Double(low + high) / 2
        func visit(_ selected: [Int], _ start: Int) {
            if selected.count == n {
                guard selected[0] % 12 == bass else { return }
                let covered = Set(selected.map { $0 % 12 })
                let missing = Set(pcs).subtracting(covered).count
                let spread = selected.last! - selected[0]
                var cost = Double(missing * 1000)
                if style == .smooth && previous.count == n {
                    cost += Double(zip(selected,previous).reduce(0) { $0 + abs($1.0 - $1.1) }) * 4
                }
                cost += style == .open ? Double(abs(spread - 24)) : Double(spread) * 0.3
                cost += abs(Double(selected.reduce(0,+)) / Double(n) - center) * 0.2
                if cost < bestCost { bestCost = cost; best = selected }
                return
            }
            guard start < pool.count else { return }
            for i in start..<pool.count {
                if selected.isEmpty && pool[i] % 12 != bass { continue }
                visit(selected + [pool[i]], i + 1)
            }
        }
        visit([],0)
        // A range too narrow for four notes yields fewer valid notes, never out-of-range notes.
        return best.isEmpty ? Array(pool.prefix(n)) : best
    }
}

struct HarmonyVoiceConfig: Equatable {
    var role: HarmonyRole
    var bias: Double
    var low: Int
    var high: Int
    var maximumNotes: Int
    var holdCommon = false
    var newNotes = 3
}
struct HarmonyVoiceData {
    var config: HarmonyVoiceConfig
    var tones: [[Int]]
    var roots: [[Int]]
    var voicings: [[Int]]
}

/// A bounded, deterministic next-chord scorer. Context supplies cadence direction;
/// diatonic membership and shared voices supply a musically useful fallback.
enum ChordSuggestion {
    static func next(_ settings: HarmonySettings, key: Int, scale: Scale) -> ProgressionStep {
        let history = settings.steps.compactMap { try? Chord.parse($0.symbol,key:key,scale:scale) }
        let last = history.last
        let duration = settings.steps.last?.duration ?? 2
        let style = settings.harmonicStyle ?? .functional
        if style == .drone, let step = settings.steps.last {
            return ProgressionStep(symbol:step.symbol,duration:duration)
        }
        if style == .plateau, settings.steps.count >= 2 {
            // Extend a remembered two/four-chord loop rather than invent a cadence.
            let span = min(4,settings.steps.count)
            let step = settings.steps[settings.steps.count % span]
            return ProgressionStep(symbol:step.symbol,duration:duration)
        }
        let degrees = scale.degrees.count >= 7 ? Array(scale.degrees.prefix(7)) : Scale.major.degrees
        let names = ["C","C#","D","Eb","E","F","F#","G","Ab","A","Bb","B"]
        let suffix: [ChordQuality:String] = [.major:"",.minor:"m",.diminished:"dim",.augmented:"aug",.sus2:"sus2",.sus4:"sus4",.major7:"maj7",.minor7:"m7",.dominant7:"7",.halfDiminished7:"m7b5",.diminished7:"dim7"]
        var candidates: [Chord] = []
        for i in degrees.indices {
            let intervals = [0,2,4,6].map { offset in pitchClass(degrees[(i+offset)%degrees.count] + ((i+offset)/degrees.count)*12 - degrees[i]) }
            let quality = ChordQuality.allCases.filter { $0.intervals.count == 4 }.min {
                Set($0.intervals).symmetricDifference(intervals).count < Set($1.intervals).symmetricDifference(intervals).count
            } ?? .major7
            candidates.append(Chord(root:pitchClass(key+degrees[i]),quality:quality))
        }
        if style == .functional { candidates.append(Chord(root:pitchClass(key+7),quality:.dominant7)) }
        let tonic = candidates[0]
        func score(_ chord: Chord) -> Int {
            guard let last else { return chord == tonic ? 100 : 0 }
            let shared = Set(chord.pitchClasses).intersection(last.pitchClasses).count
            var score = shared * (style == .modal ? 7 : 2)
            score -= history.suffix(3).filter { $0 == chord }.count * 5
            if chord == last { score -= 30 }
            if style == .functional {
                let root = pitchClass(last.root-key)
                if root == 7 && chord.root == pitchClass(key) { score += 100 }
                if root == 2 && chord.root == pitchClass(key+7) { score += 80 }
                if root == 0 && chord.root == pitchClass(key+5) { score += 30 }
                if root == 5 && chord.root == pitchClass(key+7) { score += 30 }
                if pitchClass(last.root-chord.root) == 7 { score += 12 }
                if history.count >= 3 && chord.root == pitchClass(key) { score += 15 }
            } else {
                if chord.root == pitchClass(key) { score += 10 }
                if chord.quality == .dominant7 && chord.root == pitchClass(key+7) { score -= 20 }
            }
            return score
        }
        let chosen = candidates.enumerated().max { a,b in
            let x=score(a.element),y=score(b.element)
            return x == y ? a.offset > b.offset : x < y
        }!.element
        return ProgressionStep(symbol:names[chosen.root] + (suffix[chosen.quality] ?? ""),duration:duration)
    }
}
