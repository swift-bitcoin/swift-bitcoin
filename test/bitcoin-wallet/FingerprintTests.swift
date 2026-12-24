import BitcoinCrypto
import BitcoinWallet
import Testing

struct FingerprintTests {
    /// BIP32 test vector 1.
    static let master = try! ExtendedKey(seed: [UInt8](hex: "000102030405060708090a0b0c0d0e0f")!)

    @Test("A key's fingerprint is the first 4 bytes of its HASH160, in order (BIP32 test vector 1)")
    func bip32() throws {
        let fingerprint = try #require(Fingerprint("3442193e"))
        #expect(Self.master.fingerprint == fingerprint)
        #expect(fingerprint.bytes == [0x34, 0x42, 0x19, 0x3e])
        #expect(fingerprint.description == "3442193e")
        // A child records its parent's fingerprint, and a master key has the zero fingerprint as its parent.
        #expect(try Self.master.derived(at: 0, hardened: true).parentFingerprint == fingerprint)
        #expect(Self.master.parentFingerprint == .zero)
        #expect(Fingerprint.zero.bytes == [0, 0, 0, 0])
        // The serialized child key has the parent fingerprint's bytes, in order: m/0H of test vector 1.
        let serialized =
            "xpub68Gmy5EdvgibQVfPdqkBBCHxA5htiqg55crXYuXoQRKfDBFA1WEjWgP6LHhwBZeNK1VTsfTFUHCdrfp1bgwQ9xv5ski8PX9rL2dZXvgGDnw"
        let child = try ExtendedKey(serialized)
        #expect(child.parentFingerprint == fingerprint)
        #expect(child.serialized == serialized)
    }

    @Test("A fingerprint is exactly 4 bytes, or 8 hex digits")
    func validation() {
        #expect(Fingerprint([1, 2, 3]) == nil && Fingerprint([1, 2, 3, 4, 5]) == nil)
        #expect(Fingerprint([0xd3, 0x4d, 0xb3, 0x3f]) == Fingerprint("d34db33f"))
        #expect(Fingerprint("D34DB33F") == Fingerprint("d34db33f"))
        for text in ["", "d34db33", "d34db33f0", "d34db33g", "0xd34db3"] { #expect(Fingerprint(text) == nil) }
        #expect(Fingerprint(String(describing: Fingerprint("00ff00ff")!)) == Fingerprint("00ff00ff"))
    }

    @Test("A descriptor's key origin and a derivation path have the master key's fingerprint")
    func origins() throws {
        let account = try Self.master.derived(at: 84, hardened: true)
        let text = "[3442193e/84h]\(account.neutered.serialized)/0/*"
        let key = try DescriptorKey(text)
        #expect(key.origin?.fingerprint == Self.master.fingerprint)
        #expect(key.description == text)
        let path = DerivationPath(fingerprint: Self.master.fingerprint, indices: [84, 0])
        #expect(path.data.prefix(4) == [0x34, 0x42, 0x19, 0x3e])
        #expect(try DerivationPath(path.data) == path)
    }
}
