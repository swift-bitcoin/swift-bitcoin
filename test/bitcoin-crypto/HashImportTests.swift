import BitcoinCrypto
import Testing

/// Hashes as a client that imports only BitcoinCrypto calls them.
///
/// `MemberImportVisibility` checks each file's own imports, so this file stops compiling if the hash API needs
/// swift-crypto again. Don't import Crypto here.
struct HashImportTests {
    let abc = Array("abc".utf8)

    @Test func oneShot() {
        #expect(
            Array(SHA256d.hash(data: abc)) == [
                0x4f, 0x8b, 0x42, 0xc2, 0x2d, 0xd3, 0x72, 0x9b, 0x51, 0x9b, 0xa6, 0xf6, 0x8d, 0x2d, 0xa7, 0xcc,
                0x5b, 0x2d, 0x60, 0x6d, 0x05, 0xda, 0xed, 0x5a, 0xd5, 0x12, 0x8c, 0xc0, 0x3e, 0x6c, 0x63, 0x58,
            ])
        #expect(
            Array(RIPEMD160.hash(data: abc)) == [
                0x8e, 0xb2, 0x08, 0xf7, 0xe0, 0x5d, 0x98, 0x7a, 0x9b, 0x04, 0x4a, 0x8e, 0x98, 0xc6, 0xb0, 0x87,
                0xf1, 0x5a, 0x0b, 0xfc,
            ])
        #expect(
            Array(Hash160.hash(data: abc)) == [
                0xbb, 0x1b, 0xe9, 0x8c, 0x14, 0x24, 0x44, 0xd7, 0xa5, 0x6a, 0xa3, 0x98, 0x1c, 0x39, 0x42, 0xa9,
                0x78, 0xe4, 0xdc, 0x33,
            ])
    }

    @Test func inParts() {
        var sha256d = SHA256d()
        var hash160 = Hash160()
        var ripemd160 = RIPEMD160()
        for byte in abc {
            sha256d.update(data: [byte])
            hash160.update(data: [byte])
            ripemd160.update(data: [byte])
        }
        #expect(sha256d.finalize() == SHA256d.hash(data: abc))
        #expect(hash160.finalize() == Hash160.hash(data: abc))
        #expect(ripemd160.finalize() == RIPEMD160.hash(data: abc))
    }

    @Test func tagged() {
        let tag = SHA256.Tag("TapLeaf")
        #expect(Array(tag.hash(data: abc)).count == 32)
    }
}
