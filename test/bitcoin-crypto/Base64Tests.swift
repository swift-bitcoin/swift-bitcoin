import BitcoinCrypto
import Testing

struct Base64Tests {
    /// Test vectors from RFC 4648, section 10.
    private static let vectors: [(decoded: [UInt8], encoded: String)] = [
        ([], ""),
        ([0x66], "Zg=="),
        ([0x66, 0x6f], "Zm8="),
        ([0x66, 0x6f, 0x6f], "Zm9v"),
        ([0x66, 0x6f, 0x6f, 0x62], "Zm9vYg=="),
        ([0x66, 0x6f, 0x6f, 0x62, 0x61, 0x7a], "Zm9vYmF6"),
    ]

    @Test func knownVectors() {
        for vector in Self.vectors {
            #expect(Base64.encode(vector.decoded) == vector.encoded)
            #expect(Base64.decode(vector.encoded) == vector.decoded)
        }
    }

    /// Every length modulo 3, so every padding case, several times over.
    @Test(arguments: 0...66)
    func roundTrips(count: Int) {
        let bytes = Self.bytes(count)
        #expect(Base64.decode(Base64.encode(bytes)) == bytes)
    }



    @Test func rejectsMalformedInput() {
        let malformed = [
            "Z", // Truncated
            "Zg",
            "Zg=",
            "Zg===", // Padding where a character is required
            "Zg=Zg==",
            "Zg==Zm9v", // Padding before the end
            "Zm 9v", // Whitespace
            "Zm9v\n",
            "Zm9v-", // The URL-safe alphabet is not accepted
        ]
        for text in malformed {
            #expect(Base64.decode(text) == nil, "\(text)")
        }
    }

    private static func bytes(_ count: Int) -> [UInt8] {
        (0..<count).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) }
    }
}
