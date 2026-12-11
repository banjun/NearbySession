import Foundation
import Network
import Combine

@MainActor final class Server {
    let listener: NWListener
    var connections: [NWConnection] = []
    let unrecoverableErrors: [NWError] = [.posix(.ENODATA), .posix(.ECANCELED)]
    private let queue = DispatchQueue(label: "\(#fileID):\(#line)")
    let sessionID: UUID

    private let receivedPacket = CurrentValueSubject<Data?, Never>(nil)
    var receivedPackets: some Publisher<Data, Never> {receivedPacket.compactMap(\.self)}

    init(serviceType: String, includePeerToPeer: Bool = true, sessionID: UUID, dtls: NWProtocolTLS.Options?) {
        self.sessionID = sessionID
        let params = NWParameters(dtls: dtls, udp: .init())
        params.includePeerToPeer = includePeerToPeer
        params.allowLocalEndpointReuse = true
        listener = try! NWListener(service: .init(name: sessionID.uuidString, type: serviceType), using: params)
        listener.newConnectionHandler = { [weak self] conn in
            Task {await self?.append(connection: conn)}
        }
    }
    
    func start() {
        listener.start(queue: queue)
    }

    func stop() {
        listener.cancel()
        connections.forEach {remove(connection: $0)}
    }

    private func append(connection conn: NWConnection) {
        connections.append(conn)
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .setup: NSLog("%@", "NearbyServer.\(#function) setup")
            case .waiting(_): NSLog("%@", "NearbyServer.\(#function) waiting")
            case .preparing: NSLog("%@", "NearbyServer.\(#function) preparing")
            case .ready: NSLog("%@", "NearbyServer.\(#function) ready")
            case .failed(_):
                NSLog("%@", "NearbyServer.\(#function) failed")
                Task {await self?.remove(connection: conn)}
            case .cancelled:
                NSLog("%@", "NearbyServer.\(#function) cancelled")
                Task {await self?.remove(connection: conn)}
            @unknown default:
                NSLog("%@", "NearbyServer.\(#function) @unknown default")
                Task {await self?.remove(connection: conn)}
            }
        }

        conn.start(queue: queue)
        Task { [weak self] in
            guard let self else { return }
            let packets = AsyncStream<Data> { continuation in
                @Sendable func receive() {
                    conn.receiveMessage { content, contentContext, isComplete, error in
                        if let content {
                            continuation.yield(content)
                        }
                        if let error, self.unrecoverableErrors.contains(error) {
                            continuation.finish()
                            return
                        }
                        // recursive call
                        switch conn.state {
                        case .setup, .waiting, .preparing, .ready: receive()
                        case .failed,.cancelled: break
                        @unknown default: break
                        }
                    }
                }
                continuation.onTermination = { [weak self] _ in
                    Task {await self?.remove(connection: conn)}
                }
                receive()
            }
            for await packet in packets {
                receivedPacket.send(packet)
            }
        }
    }

    private func remove(connection: NWConnection) {
        connection.cancel()
        connections = connections.filter {$0 !== connection}
    }
}
