import Foundation
import Combine

nonisolated public struct Envelope: Codable, Sendable {
    public var header: Header
    public struct Header: Codable, Sendable {
        public var from: UUID
        public var timestamp: Date = .init()
        public var segmentation: Segmentation?
        public struct Segmentation: Codable, Sendable {
            public var payloadID: UUID
            public var seq: Int
            public var total: Int
        }
    }
    public var payload: Data

    nonisolated public static func encode<E: TopLevelEncoder>(encoder: E, sessionID: UUID, segmentationMaxSize: Int, content: any Encodable) throws -> [Data] where E.Output == Data {
        var payload = try encoder.encode(content)

        let total = ((payload.count - 1) / segmentationMaxSize) + 1
        if total <= 1 {
            // no need for segmentation
            let envelope = Envelope(header: .init(from: sessionID), payload: payload)
            return [try encoder.encode(envelope)]
        }

        // needs segmentation
        let payloadID = UUID()
        var envelopes: [Envelope] = []
        while !payload.isEmpty {
            let segment = payload.prefix(segmentationMaxSize)
            envelopes.append(Envelope(
                header: .init(
                    from: sessionID,
                    segmentation: .init(
                        payloadID: payloadID,
                        seq: envelopes.count,
                        total: total)),
                payload: segment))
            payload = payload.dropFirst(segmentationMaxSize)
        }
        return try envelopes.map {try encoder.encode($0)}
    }
}

