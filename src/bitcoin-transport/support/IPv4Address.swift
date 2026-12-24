/// An IPv4 address.
///
/// Create one from its four bytes or from dotted-decimal notation:
///
/// ```swift
/// let address = IPv4Address("192.168.0.1")
/// ```
public struct IPv4Address: Hashable, Sendable, LosslessStringConvertible {
    /// Creates an address from its bytes, in network order.
    ///
    /// Returns `nil` unless there are 4 bytes.
    public init?(_ bytes: some Collection<UInt8>) {
        guard bytes.count == Self.byteCount else { return nil }
        self.bytes = Array(bytes)
    }

    /// Creates an address from dotted-decimal notation, such as `127.0.0.1`.
    ///
    /// Returns `nil` unless `description` is four decimal numbers from 0 to 255, separated by dots, without leading
    /// zeros.
    public init?(_ description: String) {
        let parts = description.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == Self.byteCount else { return nil }
        var bytes = [UInt8]()
        for part in parts {
            guard (1...3).contains(part.count), part.allSatisfy(\.isASCII), part.first != "0" || part.count == 1,
                let byte = UInt8(part)
            else { return nil }
            bytes.append(byte)
        }
        self.bytes = bytes
    }

    /// The address's 4 bytes, in network order.
    public let bytes: [UInt8]

    /// The address in dotted-decimal notation, such as `127.0.0.1`.
    public var description: String {
        bytes.map(String.init).joined(separator: ".")
    }

    /// `127.0.0.1`, the loopback address.
    public static let loopback = Self([127, 0, 0, 1])!

    /// `0.0.0.0`, the unspecified address.
    public static let any = Self([0, 0, 0, 0])!

    /// `255.255.255.255`, the broadcast address.
    public static let broadcast = Self([255, 255, 255, 255])!

    package static let byteCount = 4
}

extension IPv4Address {
    /// Splits an IPv4 host with an optional port, such as `127.0.0.1:8333`.
    package static func parse(_ address: String) -> (host: String, port: Int?)? {
        let regex = /([\d\.]+)(\:(\d{1,5}))?/
        guard let match = address.wholeMatch(of: regex) else { return nil }
        let port: Int? = if let portString = match.output.3 { Int(portString) } else { nil }
        return (String(match.output.1), port)
    }
}
