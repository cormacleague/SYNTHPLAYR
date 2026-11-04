import SwiftUI

struct VibeParameter: Identifiable {
    struct Choice: Identifiable {
        let label: String
        let value: Int
        var id: Int { value }
    }

    let label: String
    let group: String
    let cc: UInt8
    var lsb: UInt8? = nil
    var choices: [Choice] = []
    var id: UInt8 { cc }
    var maximum: Int { lsb == nil ? 127 : 16383 }

    func messages(channel: UInt8, value: Int) -> [[UInt8]]? {
        guard channel < 16, (0...maximum).contains(value),
              choices.isEmpty || choices.contains(where: { $0.value == value }) else { return nil }
        let status = UInt8(0xB0) | channel
        if let lsb {
            return [[status, cc, UInt8(value >> 7)], [status, lsb, UInt8(value & 127)]]
        }
        return [[status, cc, UInt8(value)]]
    }

    static func toggle(_ label: String, _ group: String, _ cc: UInt8) -> Self {
        Self(label: label, group: group, cc: cc,
             choices: [Choice(label: "Off", value: 0), Choice(label: "On", value: 127)])
    }
}

extension Profile {
    // Source references and MIDI receive requirements are in MIDI-PROFILES.md.
    var vibeParameters: [VibeParameter] {
        switch self {
        case .software: return []
        case .matriarch:
            return [
                .init(label: "Mod wheel", group: "Modulation", cc: 1, lsb: 33),
                .init(label: "Mod rate", group: "Modulation", cc: 3, lsb: 35),
                .init(label: "Noise cutoff", group: "Modulation", cc: 9, lsb: 41),
                .init(label: "Glide time", group: "Modulation", cc: 5, lsb: 37),
                .toggle("Glide", "Modulation", 65),
                .init(label: "Delay time", group: "Delay", cc: 12, lsb: 44),
                .init(label: "Delay spacing", group: "Delay", cc: 13, lsb: 45),
                .toggle("Ping pong", "Delay", 88),
                .toggle("Delay sync", "Delay", 89),
                .init(label: "Osc 2 tune", group: "Oscillators", cc: 16, lsb: 48),
                .init(label: "Osc 3 tune", group: "Oscillators", cc: 17, lsb: 49),
                .init(label: "Osc 4 tune", group: "Oscillators", cc: 18, lsb: 50),
                .toggle("Hard sync", "Oscillators", 80)
            ]
        case .sirin:
            return [
                .init(label: "Cutoff", group: "Filter", cc: 19),
                .init(label: "Resonance", group: "Filter", cc: 21),
                .init(label: "Envelope amt", group: "Filter", cc: 22),
                .init(label: "Key tracking", group: "Filter", cc: 20),
                .init(label: "LFO rate", group: "Modulation", cc: 3),
                .init(label: "LFO → pitch", group: "Modulation", cc: 13),
                .init(label: "LFO → filter", group: "Modulation", cc: 12),
                .init(label: "Mod wheel", group: "Modulation", cc: 1),
                .toggle("LFO MIDI sync", "Modulation", 87),
                .toggle("LFO retrigger", "Modulation", 82),
                .init(label: "Filter attack", group: "Envelopes", cc: 23),
                .init(label: "Filter decay", group: "Envelopes", cc: 24),
                .init(label: "Filter sustain", group: "Envelopes", cc: 25),
                .init(label: "Amp attack", group: "Envelopes", cc: 28),
                .init(label: "Amp decay", group: "Envelopes", cc: 29),
                .init(label: "Amp sustain", group: "Envelopes", cc: 30),
                .toggle("Release", "Envelopes", 72),
                .init(label: "Osc 1 level", group: "Oscillators", cc: 15),
                .init(label: "Osc 2 level", group: "Oscillators", cc: 16),
                .init(label: "Osc 2 tune", group: "Oscillators", cc: 17),
                .init(label: "Glide time", group: "Oscillators", cc: 5),
                .toggle("Glide", "Oscillators", 65)
            ]
        case .phase8:
            return [
                .init(label: "Mod depth", group: "Motion", cc: 28),
                .init(label: "Mod rate", group: "Motion", cc: 29),
                .init(label: "Air", group: "Motion", cc: 30),
                .init(label: "Shift", group: "Motion", cc: 90),
                .init(label: "Mod type", group: "Motion", cc: 92, choices: [
                    .init(label: "Tremolo", value: 0), .init(label: "Pitch envelope", value: 64),
                    .init(label: "AM / ring", value: 127)
                ])
            ] + (0..<8).map { slot in
                VibeParameter(label: "Envelope \(slot + 1)", group: slot < 4 ? "Slots 1–4" : "Slots 5–8",
                              cc: UInt8(20 + slot))
            }
        }
    }

    var vibeGroups: [String] {
        vibeParameters.reduce(into: []) { groups, parameter in
            if !groups.contains(parameter.group) { groups.append(parameter.group) }
        }
    }

    var vibeHint: String {
        switch self {
        case .software: "Generic MIDI notes and velocity; hardware CCs require a documented profile."
        case .matriarch: "Noise cutoff affects the noise source. Main filter cutoff, resonance, delay mix and feedback use the hardware controls."
        case .sirin: "Mod wheel scales both LFO amounts. Envelope decay also controls release when Release is on."
        case .phase8: "Enable MIDI CC RX on Phase8. Envelope controls address the eight resonator slots."
        }
    }
}

struct VibesPanel: View {
    @Binding var track: Track
    let available: Bool
    let change: (UInt8, Int) -> Void
    private var group: String {
        track.profile.vibeGroups.contains(track.vibeGroup) ? track.vibeGroup : track.profile.vibeGroups[0]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("vibes").font(.system(.headline, design: .monospaced))
                Spacer()
                Text("hardware").font(Theme.labelFont).foregroundColor(.secondary)
            }
            Picker("Section", selection: Binding(get: { group }, set: { track.vibeGroup = $0 })) {
                ForEach(track.profile.vibeGroups, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(track.profile.vibeParameters.filter { $0.group == group }) { parameter in
                        if parameter.choices.isEmpty {
                            Knob(label: parameter.label, value: Binding(
                                get: { Double(track.vibeValues[parameter.cc] ?? parameter.maximum / 2) / Double(parameter.maximum) },
                                set: { change(parameter.cc, Int(($0 * Double(parameter.maximum)).rounded())) }),
                                 range: 0...1, defaultValue: 0.5, accent: Theme.accent(track.profile),
                                 displayText: track.vibeValues[parameter.cc].map {
                                     "\(Int(Double($0) / Double(parameter.maximum) * 100))%"
                                 } ?? "—")
                                .help("CC \(parameter.cc). Dash means the hardware value is unknown. Move to send.")
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(parameter.label).font(.caption)
                                Picker(parameter.label, selection: Binding(
                                    get: { track.vibeValues[parameter.cc] ?? -1 },
                                    set: { change(parameter.cc, $0) })) {
                                    Text("—").tag(-1)
                                    ForEach(parameter.choices) { Text($0.label).tag($0.value) }
                                }.labelsHidden()
                            }
                        }
                    }
                }
                .padding(4)
            }
            .frame(height: 168)
            .disabled(!available)
            Text(track.usesPreview ? "Choose a hardware output to use Vibes." : track.profile.vibeHint)
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Move a control to send. Values reflect your last send.")
                .font(.caption2).foregroundColor(.secondary)
        }
        .padding(14)
        .frame(width: 290)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panelBottom.opacity(0.95)))
    }
}
