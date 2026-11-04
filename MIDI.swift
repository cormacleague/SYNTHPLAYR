import CoreMIDI
import Foundation

struct Destination: Identifiable {
    let id: UInt32
    let name: String
    var uniqueID: Int32? = nil
}

final class MIDI {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    let status: OSStatus

    init() {
        let result = MIDIClientCreate("SYNTHPLAYR" as CFString, nil, nil, &client)
        status = result == 0 ? MIDIOutputPortCreate(client, "Output" as CFString, &port) : result
    }

    deinit {
        if port != 0 { MIDIPortDispose(port) }
        if client != 0 { MIDIClientDispose(client) }
    }

    func destinations() -> [Destination] {
        (0..<MIDIGetNumberOfDestinations()).compactMap { index in
            let endpoint = MIDIGetDestination(index)
            guard endpoint != 0 else { return nil }
            var label: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &label)
            let name = label.map { $0.takeRetainedValue() as String } ?? "MIDI output"
            var uniqueID: Int32 = 0
            let validID = MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &uniqueID) == noErr
            return Destination(id: endpoint, name: "\(name) [\(endpoint)]", uniqueID: validID ? uniqueID : nil)
        }
    }

    func send(_ route: Route, _ bytes: [UInt8]) -> Bool {
        guard status == 0 else { return false }
        var packet = MIDIPacketList()
        return withUnsafeMutablePointer(to: &packet) { list in
            bytes.withUnsafeBufferPointer { buffer in
                let start = MIDIPacketListInit(list)
                _ = MIDIPacketListAdd(list, MemoryLayout<MIDIPacketList>.size,
                                      start, 0, buffer.count, buffer.baseAddress!)
                return MIDISend(port, route.endpoint, list) == 0
            }
        }
    }
}
