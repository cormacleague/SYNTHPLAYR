import Foundation
import SwiftUI
private typealias DiagnosticState<Value> = SwiftUI.State<Value>

final class MIDITrace {
    private let lock=NSLock()
    private struct Entry { let route: Route; let bytes: [UInt8]; let success: Bool }
    private var rows:[Entry]=[]
    func record(_ route:Route,_ bytes:[UInt8],success:Bool) {
        lock.lock();defer { lock.unlock() }
        rows.append(Entry(route: route, bytes: bytes, success: success))
        if rows.count > 128 { rows.removeFirst(rows.count - 128) }
    }
    func recent() -> [String] {
        lock.lock(); let entries = Array(rows.suffix(16)); lock.unlock()
        return entries.map { item in
            "\(item.route.endpoint == UInt32.max ? "internal" : String(item.route.endpoint)) ch\(item.route.channel + 1) " + item.bytes.map { String(format:"%02X",$0) }.joined(separator:" ") + (item.success ? "" : " FAILED")
        }
    }
}

struct DiagnosticsPanel: View {
    @ObservedObject var session:Session
    @DiagnosticState private var expanded=false
    @DiagnosticState private var selected:UUID?=nil
    @DiagnosticState private var cc:UInt8=1
    @DiagnosticState private var amount=0.5
    private var track:Track? { session.tracks.first { $0.id == selected } }
    var body: some View {
        DisclosureGroup("MIDI diagnostics",isExpanded:$expanded) {
            VStack(alignment:.leading,spacing:8) {
                Picker("track",selection:$selected) {
                    Text("select track").tag(Optional<UUID>.none)
                    ForEach(Array(session.tracks.enumerated()),id:\.element.id) { i,t in Text("\(i + 1) · \(t.displayName)").tag(Optional(t.id)) }
                }.labelsHidden().onChange(of: selected) { _ in cc = track?.profile.vibeParameters.first?.cc ?? 0 }
                Button("test note") {
                    guard var track else { return }
                    track.enabled=true;track.density=1;track.euclidean=false;track.division=1
                    session.play([track],bpm:60,root:session.root,scale:session.scale,includeModules:false)
                    if session.running { let run = session.playbackID; DispatchQueue.main.asyncAfter(deadline:.now()+0.2) { if session.playbackID == run { session.stop() } } }
                }.disabled(session.running || session.fault || track == nil)
                if let track, !track.usesPreview, !track.profile.vibeParameters.isEmpty {
                    Picker("CC",selection:$cc) {
                        ForEach(track.profile.vibeParameters.filter { $0.choices.isEmpty }) { Text($0.label).tag($0.cc) }
                    }.labelsHidden()
                    Slider(value:$amount,in:0...1)
                    Button("send selected CC") {
                        guard let parameter=track.profile.vibeParameters.first(where: { $0.cc == cc && $0.choices.isEmpty }) else { return }
                        session.changeVibe(track.id,cc:cc,value:Int((amount * Double(parameter.maximum)).rounded()))
                    }.disabled(session.fault)
                }
                TimelineView(.animation(minimumInterval:0.25,paused:!expanded)) { _ in
                    Text(session.trace.recent().joined(separator:"\n")).font(.system(size:9,design:.monospaced)).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }
                Text("outgoing bytes; delivery success does not confirm the synth received them").font(.caption2).foregroundColor(.secondary)
            }.padding(.top,8)
        }
    }
}
