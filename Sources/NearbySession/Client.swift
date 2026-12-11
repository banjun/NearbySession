import Foundation
import Network
import Combine

@MainActor final class Client {
    private let browser: NWBrowser
    private let params: NWParameters
    private let queue = DispatchQueue(label: "\(#fileID):\(#line)")
    public let sessionID: UUID
    public private(set) var connections: [NWConnection] = []

    init(serviceType: String, includePeerToPeer: Bool = true, sessionID: UUID, dtls: NWProtocolTLS.Options?) {
        self.sessionID = sessionID

        params = NWParameters(dtls: dtls, udp: .init())
        params.includePeerToPeer = includePeerToPeer
        browser = NWBrowser(for: .bonjour(type: serviceType, domain: nil), using: params)
        browser.browseResultsChangedHandler = { [weak self] results, changes in
            Task {await self?.browserResultsChanged(results, changes)}
        }
    }

    func start() {
        browser.start(queue: queue)
    }

    func stop() {
        connections.forEach {remove(connection: $0)}
        browser.cancel()
    }

    private func browserResultsChanged(_ results: Set<NWBrowser.Result>, _ changes: Set<NWBrowser.Result.Change>) {

        let newEndpoints = Set(results.map(\.endpoint)).subtracting(connections.map(\.endpoint))
        for endpoint in newEndpoints {
            switch endpoint {
            case .service(name: let name, type: _, domain: _, interface: _):
                guard name != sessionID.uuidString else {
                    NSLog("%@", "ignore my own endpoint: \(endpoint)")
                    continue
                }
                append(connection: NWConnection(to: endpoint, using: params))
            default:
                break
            }
        }
    }

    private func append(connection: NWConnection) {
        connections.append(connection)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .setup: NSLog("%@", "NearbyClient.\(#function) setup")
            case .waiting(_): NSLog("%@", "NearbyClient.\(#function) waiting")
            case .preparing: NSLog("%@", "NearbyClient.\(#function) preparing")
            case .ready: NSLog("%@", "NearbyClient.\(#function) ready")
            case .failed(_): NSLog("%@", "NearbyClient.\(#function) failed")
                Task {await self?.remove(connection: connection)}
            case .cancelled: NSLog("%@", "NearbyClient.\(#function) cancelled")
                Task {await self?.remove(connection: connection)}
            @unknown default: NSLog("%@", "NearbyClient.\(#function) @unknown default")
                Task {await self?.remove(connection: connection)}
            }
        }
        connection.start(queue: queue)
    }

    func sendToAllConnections(content: Data) async -> Int {
        await send(content: content, to: connections)
    }
    func send(content: Data, to: [NWConnection]) async -> Int {
        return await withTaskGroup(of: Int.self, returning: Int.self) { group in
            for connection in connections {
                group.addTask {
                    await withCheckedContinuation { continuation in
                        connection.send(content: content, completion: .contentProcessed { error in
                            if case let error as NSError = error {
                                if error.domain == NSPOSIXErrorDomain && error.code == ECONNREFUSED {
                                    // obvious abandoned connection
                                    connection.cancel()
                                } else {
                                    //
                                }
                            }
                            continuation.resume(returning: error == nil ? 1 : 0)
                        })
                    }
                }
            }
            var count = 0
            for await r in group { count += r }
            return count
        }
    }

    private func remove(connection: NWConnection) {
        connection.cancel()
        connections = connections.filter {$0 !== connection}
    }
}
