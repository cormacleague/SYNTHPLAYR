import SwiftUI

struct ConfigurationSidebar: View {
    @ObservedObject var session: Session
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text("configuration").font(.headline.monospaced())
                Button("save session",action:session.saveSessionFile)
                Button("open session",action:session.openSessionFile)
                ForEach($session.tracks) { $track in
                    VStack(alignment:.leading,spacing:5) {
                        Text(track.usesPreview ? track.internalSettings.sound.rawValue : track.profile.rawValue).font(.caption.bold())
                        Picker("output",selection:Binding(get:{track.destination},set:{track.destination=$0;track.vibeValues=[:]})) {
                            Text("select output").tag(UInt32(0))
                            Text("internal synth").tag(PreviewSynth.endpoint)
                            ForEach(session.outputs) { Text($0.name).tag($0.id) }
                        }.labelsHidden()
                        Stepper("MIDI ch \(track.channel)",value:$track.channel,in:1...16).disabled(track.usesPreview)
                    }.disabled(session.running && track.enabled).padding(8).background(Color.white.opacity(0.04)).cornerRadius(8)
                }
                DiagnosticsPanel(session: session)
                Text("turn a track off to edit its routing; other tracks keep playing").font(.caption).foregroundColor(.secondary)
            }.padding(10)
        }.frame(width:220).background(RoundedRectangle(cornerRadius:12).fill(Theme.panelBottom.opacity(0.95)))
            .disabled(session.fault)
    }
}

struct PerformanceTrack: View {
    @Binding var track: Track
    @ObservedObject var session: Session
    var body: some View {
        HStack(spacing:14) {
            NoteLED(route:track.route,color:Theme.accent(track.profile),running:session.running,activity:session.activity)
            VStack(alignment:.leading) {
                Text(track.usesPreview ? track.internalSettings.sound.rawValue : track.profile.rawValue).font(.headline)
                Text(track.harmonyRole.rawValue).font(.caption).foregroundColor(.secondary)
                Toggle("on",isOn:$track.enabled)
                Toggle("mute",isOn:$track.muted)
            }.frame(width:155,alignment:.leading)
            VStack {
                Text("hit chance \(Int(track.density * 100))%").font(.caption)
                Slider(value:$track.density,in:0...1)
            }.frame(maxWidth:180)
            VStack {
                Text("pitch variation \(Int(track.noise.pitch * 100))%").font(.caption)
                Slider(value:$track.noise.pitch,in:0...1)
            }.frame(maxWidth:180)
            Toggle("freeze",isOn:$track.noise.frozen)
            if track.usesPreview {
                Knob(label:"tone",value:$track.internalSettings.tone,range:0...1,defaultValue:0.5,accent:.mint)
                Knob(label:"level",value:$track.internalSettings.level,range:0...1,defaultValue:0.55,accent:.mint)
            } else {
                ForEach(Array(track.profile.vibeParameters.filter { $0.choices.isEmpty }.prefix(2))) { parameter in
                    Knob(label:parameter.label,value:Binding(get:{Double(track.vibeValues[parameter.cc] ?? parameter.maximum / 2) / Double(parameter.maximum)},
                        set:{session.changeVibe(track.id,cc:parameter.cc,value:Int(($0 * Double(parameter.maximum)).rounded()))}),range:0...1,defaultValue:0.5,accent:Theme.accent(track.profile),
                         displayText:track.vibeValues[parameter.cc].map { "\(Int(Double($0) / Double(parameter.maximum) * 100))%" } ?? "—")
                        .disabled(!session.outputs.contains { $0.id == track.destination })
                }
            }
            Spacer(minLength:0)
        }.padding(12).background(RoundedRectangle(cornerRadius:12).fill(Theme.panelBottom.opacity(0.95)))
            .disabled(session.fault)
    }
}

struct PerformanceGlobals: View {
    @ObservedObject var session: Session
    var body: some View {
        HStack(spacing:16) {
            VStack(alignment:.leading) {
                Text("order ↔ chaos \(Int(session.chaos * 100))%").font(.caption)
                Slider(value:$session.chaos,in:0...1).accessibilityLabel("global randomness")
            }.frame(maxWidth:220)
            VStack(alignment:.leading) {
                Text("heads \(Int(session.decision.headsProbability * 100))%").font(.caption)
                Slider(value:$session.decision.headsProbability,in:0...1).accessibilityLabel("coin heads probability")
            }.frame(maxWidth:200)
            DiceSelector(sides:$session.diceSides)
            Button("roll") { session.roll(wheel:false) }
            Button("spin") { session.roll(wheel:true) }
            Button("next chord",action:session.advanceHarmony)
            Text(session.rollResult).font(.caption).foregroundColor(.mint).lineLimit(2)
            Spacer(minLength:0)
        }.padding(12).background(RoundedRectangle(cornerRadius:12).fill(Theme.panelBottom.opacity(0.95)))
            .disabled(session.fault)
    }
}
