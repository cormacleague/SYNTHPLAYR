import SwiftUI
private typealias MixerState<Value> = SwiftUI.State<Value>

struct MixSlider: View {
    let label:String
    @Binding var value:Double
    var body:some View {
        VStack(alignment:.leading,spacing:2) {
            Text("\(label)  \(Int(value*100))%").font(.caption)
            Slider(value:$value,in:0...1).accessibilityLabel(label)
        }
    }
}
struct TrackMixerPanel: View {
    @Binding var track:Track
    @MixerState private var expanded=false
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("mixer · \(track.displayName)").font(.headline.monospaced())
            HStack {Toggle("Mute",isOn:$track.muted);Toggle("Solo",isOn:$track.mix.solo)}
            MixSlider(label:"Level",value:$track.mix.level)
            MixSlider(label:"Pan · L → R",value:$track.mix.pan)
            DisclosureGroup("Filters & effects",isExpanded:$expanded) {
                VStack(spacing:10) {
                    MixSlider(label:"Low-pass",value:$track.mix.lowpass)
                    MixSlider(label:"High-pass",value:$track.mix.highpass)
                    MixSlider(label:"Drive",value:$track.mix.drive)
                    MixSlider(label:"Reverb mix",value:$track.mix.reverb)
                    MixSlider(label:"Delay mix",value:$track.mix.delay)
                    Divider()
                    MixSlider(label:"Flanger mix",value:$track.mix.flange)
                    MixSlider(label:"Flanger rate",value:$track.mix.flangeRate)
                    MixSlider(label:"Flanger depth",value:$track.mix.flangeDepth)
                    Divider()
                    MixSlider(label:"Crusher mix",value:$track.mix.crush)
                    Text("\(Int(2+track.mix.bits*14)) bits · hold \(1+Int(track.mix.reduction*63)) samples").font(.caption)
                    MixSlider(label:"Bit depth",value:$track.mix.bits)
                    MixSlider(label:"Sample reduction",value:$track.mix.reduction)
                    Divider()
                    Text("Live grain cloud · last 2 seconds").font(.caption.bold())
                    Toggle("Freeze grain buffer",isOn:$track.mix.freeze)
                    MixSlider(label:"Granular mix",value:$track.mix.granular)
                    Text("grain \(Int(20+track.mix.grainSize*380)) ms · pitch \(Int((track.mix.grainPitch-0.5)*24)) st").font(.caption)
                    MixSlider(label:"Grain size",value:$track.mix.grainSize)
                    MixSlider(label:"Grain density",value:$track.mix.grainDensity)
                    MixSlider(label:"Grain pitch",value:$track.mix.grainPitch)
                    MixSlider(label:"Pitch spread",value:$track.mix.grainSpread)
                    MixSlider(label:"Buffer position",value:$track.mix.grainPosition)
                    Text("Freeze after sound has filled the buffer. Stop/Panic clears it. Waves animate mix, size, pitch and position; Turns can set them.").font(.caption).foregroundColor(.secondary)
                }.padding(.top,8)
            }
        }.padding(14).frame(width:290).glassPanel()
    }
}
struct MasterMixerPanel: View {
    @ObservedObject var session:Session
    @MixerState private var expanded=true
    var body:some View {
        DisclosureGroup("Mixer",isExpanded:$expanded) {
            VStack(alignment:.leading,spacing:9) {
                MixSlider(label:"Master · internal audio",value:Binding(get:{session.algorhythm.effects.masterVolume ?? 1},set:{session.algorhythm.effects.masterVolume=$0}))
                ForEach($session.tracks) { $track in
                    VStack(alignment:.leading,spacing:4) {
                        Text(track.displayName).font(.caption.bold())
                        Toggle("Mute",isOn:$track.muted)
                        if track.usesPreview {
                            Toggle("Solo",isOn:$track.mix.solo)
                            Slider(value:$track.mix.level,in:0...1).accessibilityLabel("\(track.displayName) mixer level")
                        } else { Text("MIDI · mix audio on your hardware").font(.caption2).foregroundColor(.secondary) }
                    }.padding(6).background(Color.white.opacity(0.04),in:RoundedRectangle(cornerRadius:6))
                }
                Text("Solo affects internal voices only. Effects are below each voice’s sound controls.").font(.caption2).foregroundColor(.secondary)
            }.padding(.top,8)
        }.padding(10).glassPanel().disabled(session.fault)
    }
}
struct BeatPanel: View {
    @ObservedObject var session:Session
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Picker("Rhythm",selection:$session.algorhythm.beatSettings.preset) {ForEach(BeatPreset.allCases) {Text($0.rawValue).tag($0)}}
                Button("Suggested tempo") {session.bpm=session.algorhythm.beatSettings.preset.suggestedTempo}
                Button("Add drum kit",action:session.addDrumKit).disabled(!session.canAddDrumKit).help(session.drumKitHelp)
            }
            HStack {
                MixSlider(label:"Hit chance",value:$session.algorhythm.beatSettings.probability)
                MixSlider(label:"Swing",value:$session.algorhythm.beatSettings.swing).disabled(session.algorhythm.beatSettings.preset == .trap)
            }
            Text(session.algorhythm.beatSettings.preset.detail).font(.caption).foregroundColor(.secondary)
            ForEach(Array(session.tracks.enumerated()),id:\.element.id) { index,track in
                HStack {
                    Text("\(index+1) · \(track.displayName)").frame(width:220,alignment:.leading)
                    Picker("Beat role",selection:Binding(get:{session.algorhythm.beatSettings.roles[track.id] ?? .auto},set:{session.algorhythm.beatSettings.roles[track.id]=$0})) {
                        ForEach(BeatRole.allCases) {Text($0.rawValue).tag($0)}
                    }.frame(width:180)
                    Text(track.locked || track.noise.frozen ? "Lock / Freeze protects this rhythm" : session.algorhythm.beatSettings.role(track).rawValue)
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            Text("Auto follows internal kick, snare/clap and hats/shaker. Assign other voices explicitly, including hardware. Beat overrides timing; Blur can still shape pitch and sound. Patterns join the shared bar grid live; MIDI notes and channels remain yours.")
                .font(.caption).foregroundColor(.secondary)
        }.padding(.top,8)
    }
}
