import Foundation

enum DecisionAction: String, CaseIterable, Identifiable, Codable {
    case motif = "motif", repeatNote = "repeat note", up = "up a degree", down = "down a degree"
    case octave = "octave up", rest = "rest", sustain = "sustain", chordTone = "chord tone"
    case degree = "mapped degree", walk = "random walk", wheel = "weighted wheel", die = "roll die"
    var id: Self { self }
    static var faces: [Self] { allCases.filter { $0 != .die } }
}
struct ChanceConfig: Codable, Equatable {
    var enabled = false
    var coin = true
    var headsProbability = 0.7
    var heads = DecisionAction.motif
    var tails = DecisionAction.die
    var sides = 8
    var faces: [DecisionAction] = [.motif,.up,.down,.repeatNote,.octave,.rest,.chordTone,.walk,.degree,.sustain,
        .motif,.up,.down,.repeatNote,.octave,.rest,.chordTone,.walk,.degree,.sustain]
    var degrees = Array(0..<20)
    func decide(random: inout PhraseRandom) -> NoteDecision {
        let branch = coin ? (Double.random(in: 0..<1, using: &random) < headsProbability ? heads : tails) : .die
        guard branch == .die else { return NoteDecision(action: branch) }
        let face = Int.random(in: 0..<sides, using: &random)
        return NoteDecision(action: faces[face], degree: degrees[face])
    }
}
struct NoteDecision {
    var action = DecisionAction.motif
    var degree = 0
}
