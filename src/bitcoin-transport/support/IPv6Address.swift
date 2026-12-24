/// An IPv6 address.
///
/// Create one from its 16 bytes, from the text notation of [RFC 4291], or from an IPv4 address, which it maps:
///
/// ```swift
/// let address = IPv6Address("2001:db8::1")
/// let mapped = IPv6Address(.loopback as IPv4Address) // ::ffff:127.0.0.1
/// ```
///
/// [RFC 4291]: https://www.rfc-editor.org/rfc/rfc4291#section-2.2
public struct IPv6Address: Hashable, Sendable, LosslessStringConvertible {
    /// Creates an address from its bytes, in network order.
    ///
    /// Returns `nil` unless there are 16 bytes.
    public init?(_ bytes: some Collection<UInt8>) {
        guard bytes.count == Self.byteCount else { return nil }
        self.bytes = Array(bytes)
    }

    /// Creates the IPv4-mapped address of an IPv4 address: `::ffff:` followed by its 4 bytes.
    public init(_ ipv4: IPv4Address) {
        bytes = mappedPrefix + ipv4.bytes
    }

    /// Creates an address from its text notation, such as `2001:db8::1` or `::ffff:192.0.2.1`.
    ///
    /// Returns `nil` unless `description` is eight groups of up to four hexadecimal digits, separated by colons,
    /// with at most one `::` standing for groups of zeros. The last two groups may be written as an IPv4 address.
    /// Zone indices, such as `%en0`, aren't supported.
    public init?(_ description: String) {
        var text = description
        if let lastColon = text.lastIndex(of: ":"), text[lastColon...].contains(".") {
            guard let ipv4 = IPv4Address(String(text[text.index(after: lastColon)...])) else { return nil }
            let high = UInt16(ipv4.bytes[0]) << 8 | UInt16(ipv4.bytes[1])
            let low = UInt16(ipv4.bytes[2]) << 8 | UInt16(ipv4.bytes[3])
            text = String(text[...lastColon]) + String(high, radix: 16) + ":" + String(low, radix: 16)
        }

        func groups(_ text: Substring) -> [UInt16]? {
            guard !text.isEmpty else { return [] }
            var groups = [UInt16]()
            for part in text.split(separator: ":", omittingEmptySubsequences: false) {
                guard (1...4).contains(part.count), let group = UInt16(part, radix: 16) else { return nil }
                groups.append(group)
            }
            return groups
        }

        let halves = text.split(separator: "::", omittingEmptySubsequences: false)
        let words: [UInt16]
        switch halves.count {
        case 1:
            guard let all = groups(halves[0]), all.count == 8 else { return nil }
            words = all
        case 2:
            guard let head = groups(halves[0]), let tail = groups(halves[1]), head.count + tail.count <= 7 else {
                return nil
            }
            words = head + [UInt16](repeating: 0, count: 8 - head.count - tail.count) + tail
        default:
            return nil
        }
        bytes = words.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xff)] }
    }

    /// The address's 16 bytes, in network order.
    public let bytes: [UInt8]

    /// The IPv4 address this address maps, if it's an IPv4-mapped address.
    public var ipv4Address: IPv4Address? {
        bytes.starts(with: mappedPrefix) ? IPv4Address(bytes.dropFirst(mappedPrefix.count)) : nil
    }

    /// The address in the text notation of [RFC 5952], such as `2001:db8::1`.
    ///
    /// The longest run of two or more zero groups is written as `::`, and IPv4-mapped addresses end in dotted-decimal
    /// notation.
    ///
    /// [RFC 5952]: https://www.rfc-editor.org/rfc/rfc5952
    public var description: String {
        if let ipv4Address { return "::ffff:\(ipv4Address)" }
        let words = stride(from: 0, to: bytes.count, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }

        var longest = 0..<0
        var start = Int?.none
        for index in 0...words.count {
            if index < words.count, words[index] == 0 {
                start = start ?? index
            } else if let runStart = start {
                if index - runStart > longest.count { longest = runStart..<index }
                start = nil
            }
        }

        func hex(_ words: ArraySlice<UInt16>) -> String {
            words.map { String($0, radix: 16) }.joined(separator: ":")
        }
        guard longest.count > 1 else { return hex(words[...]) }
        return hex(words[..<longest.lowerBound]) + "::" + hex(words[longest.upperBound...])
    }

    /// `::1`, the loopback address.
    public static let loopback = Self([UInt8](repeating: 0, count: 15) + [1])!

    /// `::`, the unspecified address.
    public static let any = Self([UInt8](repeating: 0, count: 16))!

    package static let byteCount = 16

    /// The address of a host: an IPv6 address, possibly in brackets, or an IPv4 address, which it maps; or ``any``.
    package static func fromHost(_ host: String) -> Self {
        let unbracketed = host.hasPrefix("[") && host.hasSuffix("]") ? String(host.dropFirst().dropLast()) : host
        if let address = Self(unbracketed) { return address }
        if let ipv4 = IPv4Address(host) { return Self(ipv4) }
        return .any
    }
}

extension IPv6Address {
    /// Splits a bracketed IPv6 host with an optional port, such as `[::1]:8333`.
    package static func parse(_ address: String) -> (host: String, port: Int?)? {
        let regex = /(\[[\d\:A-Fa-f]+\])(\:(\d{1,5}))?/
        guard let match = address.wholeMatch(of: regex) else { return nil }
        let port: Int? = if let portString = match.output.3 { Int(portString) } else { nil }
        return (String(match.output.1), port)
    }
}

private let mappedPrefix = [UInt8](repeating: 0, count: 10) + [0xff, 0xff]
