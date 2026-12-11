import Foundation
import Network
import Combine
import Observation

@MainActor @Observable public final class Session {
    /// for iOS,iPadOS,visionOS target, include this to Bonjour Services of Info.plist, and provide Privacy LAN Usage Description
    /// example value: `"_nearbysession._udp"`
    public let serviceType: String
    public private(set) var sessionID: UUID?
    @ObservationIgnored private var server: Server? {didSet {oldValue?.stop()}}
    @ObservationIgnored private var client: Client? {didSet {oldValue?.stop()}}
    @ObservationIgnored private var sessionCancellables: Set<AnyCancellable> = []

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let segmentationMaxSize: Int
    private let udpReorder = UDPReorder()

    public let receivedPacket = CurrentValueSubject<(payload: Data, sender: UUID)?, Never>(nil)
    public var receivedPackets: some Publisher<(payload: Data, sender: UUID), Never> {receivedPacket.compactMap(\.self)}

    public init(serviceType: String, segmentationMaxSize: Int = 700) {
        self.serviceType = serviceType
        self.segmentationMaxSize = segmentationMaxSize
    }

    public func start(dtls: NWProtocolTLS.Options? = nil) {
        sessionCancellables.removeAll()

        let sessionID = UUID()
        self.sessionID = sessionID
        let server = Server(serviceType: serviceType, sessionID: sessionID, dtls: dtls)
        self.server = server
        let client = Client(serviceType: serviceType, sessionID: sessionID, dtls: dtls)
        self.client = client

        server.receivedPackets.sink { [weak self, decoder, udpReorder] packet in
            do {
                let envelope = try decoder.decode(Envelope.self, from: packet)
                if let content = udpReorder.process(envelope: envelope) {
                    self?.receivedPacket.send((payload: content.payload, sender: content.header.from))
                }
            } catch {

            }
        }
        .store(in: &sessionCancellables)

        server.start()
        client.start()
    }

    public func stop() {
        sessionCancellables.removeAll()
        sessionID = nil
        server = nil
        client = nil
    }

    public func sendToAllConnections(content: any Encodable) async throws {
        guard let sessionID else { return }
        let segments = try Envelope.encode(encoder: encoder, sessionID: sessionID, segmentationMaxSize: segmentationMaxSize, content: content)
        for s in segments {
            _ = await client?.sendToAllConnections(content: s)
        }
    }
}





