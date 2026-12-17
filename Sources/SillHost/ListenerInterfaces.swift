import Network

enum ListenerInterfaces {
    static func configureHome(_ params: NWParameters, port: NWEndpoint.Port?, loopback: Bool, wiredHomeOnly: Bool) {
        if loopback {
            bindToLoopback(params, port: port)
        } else if wiredHomeOnly && !params.includePeerToPeer {
            params.requiredInterfaceType = .wiredEthernet
        }
    }

    /// TEST ONLY (SILL_TEST_LOOPBACK): both listeners bind to 127.0.0.1 on `port` (any when nil).
    static func bindToLoopback(_ params: NWParameters, port: NWEndpoint.Port?) {
        params.requiredInterfaceType = .loopback
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port ?? .any)
    }
}
