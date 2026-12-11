import Network
import Dispatch
import Foundation

public struct DTLSOptions: Sendable {
    public var identity: dispatch_data_t
    public var psk: dispatch_data_t
}
public extension DTLSOptions {
    init(identity: String, psk: Data) {
        self.init(identity: Array(identity.utf8).withUnsafeBytes {DispatchData(bytes: $0) as dispatch_data_t},
                  psk: psk.withUnsafeBytes {DispatchData(bytes: $0) as dispatch_data_t})
    }
}

public extension NWProtocolTLS.Options {
    convenience init(dtls: DTLSOptions) {
        self.init()
        sec_protocol_options_add_pre_shared_key(securityProtocolOptions, dtls.psk, dtls.identity)
        sec_protocol_options_set_min_tls_protocol_version(securityProtocolOptions, .DTLSv12)
        sec_protocol_options_set_max_tls_protocol_version(securityProtocolOptions, .DTLSv12)
    }
}

// MARK: - convenience playground for generating random psk

import Playgrounds
import Security
#Playground {
    var buffer = Data(count: 32)
    _ = buffer.withUnsafeMutableBytes {
        SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!)
    }
    _ = "Data([" + buffer.map {String(format: "0x%02X", $0)}.joined(separator: ", ") + "])"
}
