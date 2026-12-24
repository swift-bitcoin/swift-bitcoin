import Testing

@testable import BitcoinTransport

struct IPAddressTests {
    @Test("IPv4 addresses round-trip through dotted-decimal notation")
    func ipv4() throws {
        #expect(IPv4Address.loopback.description == "127.0.0.1")
        #expect(IPv4Address("127.0.0.1") == .loopback)
        #expect(IPv4Address("0.0.0.0") == .any)
        #expect(IPv4Address("255.255.255.255") == .broadcast)
        #expect(IPv4Address([0xff, 0xff, 0xff, 0xff]) == .broadcast)
        #expect(IPv4Address.loopback.bytes == [127, 0, 0, 1])
    }

    @Test(
        "Malformed IPv4 addresses are rejected",
        arguments: ["", "10", "127.0.0", "127.0.0.1.255", "127.256.0.1", "..127..0..0..1..", "127.0.0.01", "1.2.3.-4"])
    func malformedIPv4(_ text: String) {
        #expect(IPv4Address(text) == nil)
    }

    @Test("IPv4 addresses need 4 bytes")
    func ipv4Bytes() {
        #expect(IPv4Address([1, 2, 3]) == nil)
        #expect(IPv4Address([1, 2, 3, 4, 5]) == nil)
    }

    @Test("IPv6 addresses round-trip through their RFC 5952 notation")
    func ipv6() throws {
        #expect(IPv6Address.any.description == "::")
        #expect(IPv6Address.loopback.description == "::1")
        #expect(IPv6Address("::1") == .loopback)
        #expect(IPv6Address("0:0:0:0:0:0:0:1") == .loopback)
        #expect(IPv6Address("::") == .any)
        #expect(IPv6Address("1:0:0:0:1:0:0:0")?.description == "1::1:0:0:0")
        #expect(IPv6Address("1:0:0:1:0:0:0:0")?.description == "1:0:0:1::")
        #expect(IPv6Address("1:0:0:1:0:0:0:1")?.description == "1:0:0:1::1")
        #expect(IPv6Address("2001:DB8:0:0:1:0:0:1")?.description == "2001:db8::1:0:0:1")
        #expect(IPv6Address("2001:db8:0:1:1:1:1:1")?.description == "2001:db8:0:1:1:1:1:1")
        #expect(IPv6Address("1::")?.description == "1::")
    }

    @Test("IPv6 addresses map IPv4 addresses")
    func ipv4Mapped() throws {
        let mapped = IPv6Address(IPv4Address.loopback)
        #expect(mapped.description == "::ffff:127.0.0.1")
        #expect(mapped.ipv4Address == .loopback)
        #expect(IPv6Address("::ffff:127.0.0.1") == mapped)
        #expect(IPv6Address("::ffff:7f00:1") == mapped)
        #expect(IPv6Address.loopback.ipv4Address == nil)
    }

    @Test(
        "Malformed IPv6 addresses are rejected",
        arguments: [
            "", ":", ":::", "1:::2", "1::2::3", "1:2:3:4:5:6:7", "1:2:3:4:5:6:7:8:9", "12345::", "g::",
            "1:2:3:4:5:6:7::8", "::ffff:127.0.0", "fe80::1%en0",
        ])
    func malformedIPv6(_ text: String) {
        #expect(IPv6Address(text) == nil)
    }

    @Test("A host becomes an IPv6 address")
    func fromHost() {
        #expect(IPv6Address.fromHost("127.0.0.1") == IPv6Address(IPv4Address.loopback))
        #expect(IPv6Address.fromHost("[::1]") == .loopback)
        #expect(IPv6Address.fromHost("::1") == .loopback)
        #expect(IPv6Address.fromHost("localhost") == .any)
    }
}
