import CoreMIDI
import Foundation

@main enum MIDITests {
    static func main() {
        let midi = MIDI()
        precondition(midi.status == 0, "Core MIDI failed to initialize")
        var client = MIDIClientRef()
        var destination = MIDIEndpointRef()
        let received = DispatchSemaphore(value: 0)
        precondition(MIDIClientCreate("SYNTHPLAYR test" as CFString, nil, nil, &client) == 0)
        defer { MIDIClientDispose(client) }
        precondition(MIDIDestinationCreateWithBlock(client, "SYNTHPLAYR loopback" as CFString,
                                                    &destination) { list, _ in
            let packet = list.pointee.packet
            if packet.length == 3 && packet.data.0 == 0x9F &&
                packet.data.1 == 43 && packet.data.2 == 88 {
                received.signal()
            }
        } == 0)
        defer { MIDIEndpointDispose(destination) }
        precondition(midi.destinations().contains { $0.id == destination })
        precondition(midi.send(Route(endpoint: destination, channel: 15), [0x9F, 43, 88]))
        precondition(received.wait(timeout: .now() + 3) == .success, "No MIDI packet received")
        print("PASS: Core MIDI destination discovery and byte-for-byte loopback")
    }
}
