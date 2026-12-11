# NearbySession

A lightweight Swift package for peer-to-peer nearby communication over Bonjour and UDP using Apple's `Network` framework, with automatic payload segmentation/reassembly and optional DTLS 1.2 PSK encryption.

## Requirements

- Swift 6.4+
- macOS 27+ / iOS 27+ / visionOS 27+

## Installation

Add `NearbySession` to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/banjun/NearbySession.git", branch: "main")
]
```

Or add it via Xcode (`File` > `Add Package Dependencies...`).

## Setup (iOS / iPadOS / visionOS)

Add the following keys to your app's `Info.plist`:

- **Bonjour services** (`NSBonjourServices`): include your service type (e.g. `_nearbysession._udp`)
- **Privacy - Local Network Usage Description** (`NSLocalNetworkUsageDescription`): describe why your app uses the local network

## Topology

`NearbySession` forms a **full-mesh** network without a central host or coordinator:

- Every `Session` runs both a **Server** (`NWListener`) and a **Client** (`NWBrowser`).
- Each peer's client automatically discovers and connects to all other peers' servers (ignoring its own `sessionID`).
- Calling `sendToAllConnections(content:)` broadcasts from that peer's client to every other peer's server.

![5-peer full-mesh topology](docs/topology.svg)

## Usage

### Basic Session

```swift
import Combine
import Foundation
import NearbySession

struct Message: Codable {
    let text: String
}

let session = Session(serviceType: "_nearbysession._udp")
var cancellables: Set<AnyCancellable> = []

session.receivedPackets
    .sink { packet in
        if let message = try? JSONDecoder().decode(Message.self, from: packet.payload) {
            print("Received from \(packet.sender): \(message.text)")
        }
    }
    .store(in: &cancellables)

session.start()

// Send an Encodable value to all connected peers
try await session.sendToAllConnections(content: Message(text: "Hello!"))

// Stop the session when done
session.stop()
```

### With DTLS (Pre-Shared Key)

```swift
import Foundation
import Network
import NearbySession

let psk = Data([/* 32-byte pre-shared key */])
let dtlsOptions = NWProtocolTLS.Options(dtls: DTLSOptions(identity: "my-app", psk: psk))

session.start(dtls: dtlsOptions)
```

## License

MIT License. See [LICENSE](LICENSE) for details.
