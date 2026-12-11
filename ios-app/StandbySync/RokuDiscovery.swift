import Foundation

/// Finds Roku TVs on the same Wi-Fi.
///
/// Roku devices answer ECP on port 8060 and the response includes the serial
/// number. Scanning the /24 subnet avoids needing the restricted multicast
/// entitlement that SSDP would require. Only the local network permission is
/// needed, and iOS prompts for it on first use.
enum RokuDiscovery {

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 3
        config.timeoutIntervalForResource = 3
        config.waitsForConnectivity = false
        config.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: config)
    }()

    static func scan() async -> [DiscoveredRoku] {
        guard let local = localIPv4() else { return [] }
        let parts = local.split(separator: ".")
        guard parts.count == 4 else { return [] }
        let prefix = parts.prefix(3).joined(separator: ".")

        var found = await withTaskGroup(of: DiscoveredRoku?.self) { group -> [DiscoveredRoku] in
            for host in 1...254 {
                let ip = "\(prefix).\(host)"
                group.addTask { await probe(ip: ip, timeout: 0.9) }
            }
            var results: [DiscoveredRoku] = []
            for await result in group {
                if let result { results.append(result) }
            }
            return results
        }

        // A second pass catches TVs that were slow to answer.
        if found.isEmpty {
            found = await withTaskGroup(of: DiscoveredRoku?.self) { group -> [DiscoveredRoku] in
                for host in 1...254 {
                    let ip = "\(prefix).\(host)"
                    group.addTask { await probe(ip: ip, timeout: 1.8) }
                }
                var results: [DiscoveredRoku] = []
                for await result in group {
                    if let result { results.append(result) }
                }
                return results
            }
        }

        var seen = Set<String>()
        return found
            .filter { !$0.serial.isEmpty && seen.insert($0.serial).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// One-second "is the TV still here" check used before pushing battery data.
    static func isReachable(ip: String, timeout: TimeInterval = 1.0) async -> Bool {
        await probe(ip: ip, timeout: timeout) != nil
    }

    static func probe(ip: String, timeout: TimeInterval) async -> DiscoveredRoku? {
        guard let url = URL(string: "http://\(ip):8060/query/device-info") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let fields = ECPSerialParser.parse(data)
            guard let serial = fields["serial-number"], !serial.isEmpty else { return nil }
            return DiscoveredRoku(
                ip: ip,
                name: fields["friendly-device-name"] ?? fields["model-name"] ?? "Roku",
                model: fields["model-name"] ?? "Roku",
                serial: serial
            )
        } catch {
            return nil
        }
    }

    // MARK: - Local address

    static func localIPv4() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var pointer = first
        while true {
            let interface = pointer.pointee
            guard let addr = interface.ifa_addr else {
                guard let next = interface.ifa_next else { break }
                pointer = next
                continue
            }
            let family = addr.pointee.sa_family
            if family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name.hasPrefix("en") {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len),
                                   &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let candidate = String(cString: hostname)
                        if !candidate.hasPrefix("127.") && !candidate.hasPrefix("169.254.") {
                            address = candidate
                            break
                        }
                    }
                }
            }
            guard let next = interface.ifa_next else { break }
            pointer = next
        }
        return address
    }
}

private final class ECPSerialParser: NSObject, XMLParserDelegate {
    private var fields: [String: String] = [:]
    private var current = ""
    private var buffer = ""

    static func parse(_ data: Data) -> [String: String] {
        let parser = ECPSerialParser()
        let xml = XMLParser(data: data)
        xml.delegate = parser
        xml.parse()
        return parser.fields
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        current = elementName
        buffer = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        buffer += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if !current.isEmpty {
            fields[current] = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        current = ""
    }
}
