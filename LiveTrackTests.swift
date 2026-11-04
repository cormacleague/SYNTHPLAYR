import Foundation

enum LiveTrackChecks {
    static func run() {
        let a = Route(endpoint: 101, channel: 0), b = Route(endpoint: 101, channel: 1)
        var events: [(Route,[UInt8])] = []
        var failRelease = false
        let engine = Engine { route, bytes in
            events.append((route,bytes))
            return !(failRelease && bytes[0] & 0xF0 == 0x80)
        }
        let first = Voice(route:a,profile:.matriarch,notes:[60],density:1,gate:0.9,interval:1,next:0)
        let second = Voice(route:b,profile:.sirin,notes:[48],density:1,gate:0.9,interval:1,next:0.5)
        precondition(engine.start([first]));engine.resetClock(bpm:120,turnLength:4,at:0)
        precondition(engine.tick(0))
        let preserved = engine.voices[0]
        precondition(engine.reconcile([first,second]))
        precondition(engine.voices[0].step == preserved.step && engine.voices[0].next == preserved.next)
        precondition(events.count == 1) // Addition did not release/retrigger the survivor.
        precondition(engine.tick(0.5))
        precondition(!engine.reconcile([first,first])) // Reject duplicates atomically.
        precondition(engine.voices.count == 2)
        precondition(engine.reconcile([second]))
        precondition(events.last!.0 == a && events.last!.1 == [0x80,60,0])
        precondition(engine.voices[0].step == 1 && engine.musicalTime.beats == 1)
        precondition(engine.reconcile([]));precondition(engine.tick(1))
        precondition(engine.musicalTime.beats == 2) // Empty transport keeps time.
        precondition(engine.reconcile([first]));precondition(engine.tick(1))
        failRelease = true
        precondition(!engine.reconcile([]) && engine.failed)
        failRelease = false
        precondition(engine.stop(panic:true)) // Failed retirement retained its note for cleanup.
        precondition(events.contains { $0.0 == a && $0.1 == [0x80,60,0] })

        let session = Session()
        session.engine = Engine { _,_ in true }
        session.outputs = [Destination(id:101,name:"test")]
        session.tracks[0].destination=101;session.tracks[0].enabled=true
        session.running=true
        session.reconcileTracks(at:0)
        precondition(session.engine.voices.count == 1)
        let owner=session.tracks[0].id
        session.addTrack()
        session.tracks[1].destination=101;session.tracks[1].enabled=true
        session.reconcileTracks(at:0.1)
        precondition(!session.tracks[1].enabled && session.running && session.engine.voices.count == 1)
        session.removeTrack(session.tracks[1].id) // Removing duplicate must not retire the owner.
        precondition(session.engine.voices.count == 1)
        session.tracks[0].enabled=false;session.reconcileTracks(at:0.2)
        precondition(session.running && session.engine.voices.isEmpty)
        session.tracks[0].channel=2;session.tracks[0].enabled=true;session.reconcileTracks(at:0.3)
        precondition(session.engine.voices.first?.route == b)
        session.removeTrack(owner)
        precondition(session.running && session.engine.voices.isEmpty)
        session.addTrack();precondition(session.tracks.count == 1)
        session.stop(panic:true)
        print("PASS: live admission/removal, preserved scheduling, duplicate rejection, silent transport, rerouting and failed-release recovery")
    }
}
