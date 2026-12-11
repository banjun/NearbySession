import Foundation
import Synchronization

nonisolated final class UDPReorder {
    private let buffer: Mutex<[UUID: [Int: Envelope]]> = .init([:])

    func process(envelope: Envelope) -> Envelope? {
        guard let s = envelope.header.segmentation else { return envelope }

        return buffer.withLock { buffer in
            buffer[s.payloadID, default: [:]][s.seq] = envelope

            let ss = buffer[s.payloadID]!
            if ss.count == s.total {
                let joined = Data(ss.sorted {$0.key < $1.key}.map(\.value.payload).joined())
                buffer.removeValue(forKey: s.payloadID)
                return Envelope(header: .init(from: envelope.header.from, timestamp: envelope.header.timestamp, segmentation: nil), payload: joined)
            }

            if buffer.count > 100 {
                NSLog("%@", "⚠️ UDPReorder buffer is too big. something is wrong. clear all the buffer.")
                buffer.removeAll()
            }

            return nil
        }
    }
}
