import BitcoinCrypto
import BitcoinMiniscript
import Testing

@testable import BitcoinWallet

struct DescriptorKeyTests {
    static let key = "0260b2003c386519fc9eadf2b5cf124dd8eea4c4e68d5e154050a9346ea98ce600"
    static let xpub =
        "xpub6ERApfZwUNrhLCkDtcHTcxd75RbzS1ed54G1LkBUHQVHQKqhMkhgbmJbZRkrgZw4koxb5JaHWkY4ALHY2grBGRjaDMzQLcgJvLJuZZvRcEL"
    static let xprv =
        "xprvA1RpRA33e1JQ7ifknakTFpgNXPmW2YvmhqLQYMmrj4xJXXWYpDPS3xz7iAxn8L39njGVyuoseXzU6rcxFLJ8HFsTjSyQbLYnMpCqE2VbFWc"
    static let master =
        "xprv9s21ZrQH143K31xYSDQpPDxsXRTUcvj2iNHm5NUtrGiGG5e2DtALGdso3pGz6ssrdK4PFmM8NSpSBHNqPqm55Qn3LqFtT2emdEXVYsCzC2U"

    /// BIP380's valid key expressions, which print back as written.
    @Test(arguments: [
        key,
        "04a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd5b8dec5235a0fa8722476c7709c02559e3aa73aa03918ba2d492eea75abea235",
        "[deadbeef/0h/0h/0h]\(key)", "[deadbeef/0'/0'/0']\(key)",
        "5KYZdUEo39z3FPrtuX2QbbwGnNP5zTd7yyr2SC1j299sBCnWjss", "L4rK1yDtCWekvXuE6oXD9jCYfFNV2cWRpVuPLBcCU2z8TrisoyY1",
        xpub, "[deadbeef/0h/1h/2h]\(xpub)", "[deadbeef/0h/1h/2h]\(xpub)/3/4/5", "[deadbeef/0h/1h/2h]\(xpub)/3/4/5/*",
        "\(xpub)/3h/4h/5h/*", "\(xpub)/3h/4h/5h/*h", "[deadbeef/0h/1h/2]\(xpub)/3h/4h/5h/*h",
        xprv, "[deadbeef/0h/1h/2h]\(xprv)", "[deadbeef/0h/1h/2h]\(xprv)/3/4/5", "[deadbeef/0h/1h/2h]\(xprv)/3/4/5/*",
        "\(xprv)/3h/4h/5h/*", "\(xprv)/3h/4h/5h/*h", "[deadbeef/0h/1h/2]\(xprv)/3h/4h/5h/*h",
    ])
    func validKeys(_ text: String) throws {
        #expect(try DescriptorKey(text).description == text)
    }

    @Test func mixedHardenedMarkers() throws {
        // As Bitcoin Core: a key written with any `'` prints them all as `'`.
        #expect(try DescriptorKey("[deadbeef/0'/0h/0']\(Self.key)").description == "[deadbeef/0'/0'/0']\(Self.key)")
        #expect(try DescriptorKey("\(Self.xprv)/1'/2h/*h").description == "\(Self.xprv)/1'/2'/*'")
    }

    /// BIP380's invalid key expressions.
    @Test(arguments: [
        "[deadbeef/0h/0h/0h/*]\(key)", "[deadbeef/0h/0h/0h/]\(key)", "[deadbef/0h/0h/0h]\(key)",
        "[deadbeeef/0h/0h/0h]\(key)", "[deadbeef/0f/0f/0f]\(key)", "[deadbeef/-0/-0/-0]\(key)",
        "[deadbeef/0H/0H/0H]\(key)", "[deadbeef/0h/1h/2]\(xprv)/3H/4h/5h/*H",
        "L4rK1yDtCWekvXuE6oXD9jCYfFNV2cWRpVuPLBcCU2z8TrisoyY1/0",
        "L4rK1yDtCWekvXuE6oXD9jCYfFNV2cWRpVuPLBcCU2z8TrisoyY1/*",
        "\(master)/2147483648", "\(master)/1aa", "[aaaaaaaa][aaaaaaaa]\(master)/2147483647'/0",
        "aaaaaaaa]\(master)/2147483647'/0", "[gaaaaaaa]\(master)/2147483647'/0", "[deadbeef]",
        // Wildcards only last, and not in hex keys.
        "\(xpub)/*/0", "\(key)/*",
    ])
    func invalidKeys(_ text: String) {
        #expect(throws: DescriptorError.invalidKey) { try DescriptorKey(text) }
    }

    @Test func placement() throws {
        let uncompressed =
            "04a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd5b8dec5235a0fa8722476c7709c02559e3aa73aa03918ba2d492eea75abea235"
        #expect(throws: Never.self) { try Descriptor(parsing: "pkh(\(uncompressed))") }
        #expect(throws: DescriptorError.invalidKey) { try Descriptor(parsing: "wpkh(\(uncompressed))") }
        // An uncompressed WIF key stands for an uncompressed key.
        #expect(throws: DescriptorError.invalidKey) {
            try Descriptor(parsing: "wpkh(5KYZdUEo39z3FPrtuX2QbbwGnNP5zTd7yyr2SC1j299sBCnWjss)")
        }
        #expect(throws: DescriptorError.invalidKey) { try Descriptor(parsing: "pk(\(DescriptorTests.bipXOnlyKey))") }
    }

    // MARK: BIP389

    static let xpub68 =
        "xpub68NZiKmJWnxxS6aaHmn81bvJeTESw724CRDs6HbuccFQN9Ku14VQrADWgqbhhTHBaohPX4CjNLf9fq9MYo6oDaPPLPxSb7gwQN3ih19Zm4Y"
    static let xpub69 =
        "xpub69H7F5d8KSRgmmdJg2KhpAK8SR3DjMwAdkxj3ZuxV27CprR9LgpeyGmXUbC6wb7ERfvrnKZjXoUmmDznezpbZb7ap6r1D3tgFxHmwMkQTPH"
    static let xpub661 =
        "xpub661MyMwAqRbcFW31YEwpkMuc5THy2PSt5bDMsktWQcFF8syAmRUapSCGu8ED9W6oDMSgv6Zz8idoc4a6mr8BDzTJY47LJhkJ8UB7WEGuduB"

    /// BIP389's valid multipath descriptors, with the descriptors they expand into. (Its `sh()` vector is left out:
    /// `sh()` isn't supported.)
    @Test(arguments: [
        ("pk(\(xpub68)/<0;1>)", ["pk(\(xpub68)/0)", "pk(\(xpub68)/1)"]),
        ("pkh(\(master)/<2147483647h;0>/0)", ["pkh(\(master)/2147483647h/0)", "pkh(\(master)/0/0)"]),
        (
            "wpkh([ffffffff/13h]\(xpub69)/<1;3>/2/*)",
            ["wpkh([ffffffff/13h]\(xpub69)/1/2/*)", "wpkh([ffffffff/13h]\(xpub69)/3/2/*)"]
        ),
        (
            "multi(2,\(xpub)/<1;2>/*,\(xpub68)/<3;4>/0/*)",
            ["multi(2,\(xpub)/1/*,\(xpub68)/3/0/*)", "multi(2,\(xpub)/2/*,\(xpub68)/4/0/*)"]
        ),
        ("pkh(\(xpub661)/<0;1;2>)", ["pkh(\(xpub661)/0)", "pkh(\(xpub661)/1)", "pkh(\(xpub661)/2)"]),
    ])
    func multipath(_ text: String, _ expansions: [String]) throws {
        let descriptor = try Descriptor(parsing: text)
        #expect(descriptor.isMultipath)
        #expect(descriptor.body == text)
        #expect(descriptor.singlePathDescriptors.map(\.body) == expansions)
        #expect(try Descriptor(parsing: descriptor.description) == descriptor)
    }

    /// BIP389's invalid multipath descriptors.
    @Test(arguments: [
        ("pkh(\(master)/<0;1>/<2;3>)", DescriptorError.invalidKey),
        ("pkh([deadbeef/<0;1>]\(xpub661)/0)", .invalidKey),
        (
            "tr(xpub661MyMwAqRbcF3yVrV2KyYetLMYA5mCbv4BhrKwUrFE9LZM6JRR1AEt8Jq4V4C8LwtTke6YEEdCZqgXp85YRk2j74EfJKhe3QybQ9kcUjs4/<6;7;8;9>/*,{pk(\(xpub)/<1;2;3>/0/*),pk(xpub661MyMwAqRbcGDZQUKLqmWodYLcoBQnQH33yYkkF3jjxeLvY8qr2wWGEWkiKFaaQfJCoi3HeEq3Dc5DptfbCyjD38fNhSqtKc1UHaP4ba3t/0/0/<3;4;5>/*)})",
            .mismatchedMultipath
        ),
        ("wpkh(\(xpub661)/<>/*)", .invalidKey), ("wpkh(\(xpub661)/0>/*)", .invalidKey),
        ("wpkh(\(xpub661)/<0/*)", .invalidKey), ("wpkh(\(xpub661)/<0;>/*)", .invalidKey),
        // Duplicate values.
        ("wpkh(\(xpub661)/<0;0>/*)", .invalidKey),
    ])
    func invalidMultipath(_ text: String, _ error: DescriptorError) {
        #expect(throws: error) { try Descriptor(parsing: text) }
    }

    // MARK: Derivation

    /// The reference addresses of BIP44, BIP84 and BIP86 for the mnemonic `abandon … about`.
    @Test func derivesStandardWallets() throws {
        let seed = try MnemonicPhrase(
            "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
        ).seed()
        let master = try ExtendedKey(seed: seed)
        let bip44 = try Descriptor(parsing: "pkh(\(master.serialized)/44h/0h/0h/0/*)")
        #expect(bip44.isRanged && bip44.outputScript == nil && bip44.address() == nil)
        #expect(bip44.derived(at: 0).address()?.description == "1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA")

        // A watch-only descriptor: the account's public key, with its origin.
        let account = try master.derived(at: 84, hardened: true).derived(at: 0, hardened: true)
            .derived(at: 0, hardened: true)
        let origin = "[\(master.fingerprint)/84h/0h/0h]"
        let bip84 = try Descriptor(parsing: "wpkh(\(origin)\(account.neutered.serialized)/<0;1>/*)")
        let (receive, change) = (bip84.singlePathDescriptors[0], bip84.singlePathDescriptors[1])
        #expect(receive.derived(at: 0).address()?.description == "bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu")
        #expect(receive.derived(at: 1).address()?.description == "bc1qnjg0jd8228aq7egyzacy8cys3knf9xvrerkf9g")
        #expect(change.derived(at: 0).address()?.description == "bc1q8c6fshw2dlwun7ekn9qwf37cu2rn755upcp6el")
        // PSBTs record the derivation from the master key.
        let derived = try #require(change.derived(at: 5).keys.first)
        #expect(derived.description == "\(origin)\(account.neutered.serialized)/1/5")
        #expect(
            derived.keySource
                == DerivationPath(
                    fingerprint: master.fingerprint, steps: [.hardened(84), .hardened(0), .hardened(0), 1, 5]))
        #expect(derived.keySource?.description == "\(master.fingerprint)/84h/0h/0h/1/5")
        #expect(DerivationPath("\(master.fingerprint)/84'/0h/0'/1/5") == derived.keySource)

        let bip86 = try Descriptor(parsing: "tr(\(master.serialized)/86h/0h/0h/<0;1>/*)")
        #expect(
            bip86.singlePathDescriptors[0].derived(at: 0).address()?.description
                == "bc1p5cyxnuxmeuwuvkwfem96lqzszd02n6xdcjrs20cac6yqjjwudpxqkedrcr")
        #expect(
            bip86.singlePathDescriptors[1].derived(at: 0).address()?.description
                == "bc1p3qkhfews2uk44qtvauqyr2ttdsw7svhkl9nkm9s9c3x4ax5h60wqwruhk7")
    }

    @Test func keySources() throws {
        // Without an origin, the derivation starts at the key itself.
        let xpub = try ExtendedKey(Self.xpub)
        #expect(
            try DescriptorKey("\(Self.xpub)/1/2").keySource
                == DerivationPath(fingerprint: xpub.fingerprint, indices: [1, 2]))
        let key = try #require(PublicKey([UInt8](hex: Self.key)!))
        #expect(try DescriptorKey(Self.key).keySource == DerivationPath(fingerprint: key.fingerprint, indices: []))
        #expect(try DescriptorKey("[deadbeef/1h]\(Self.key)").keySource?.indices == [1 + (1 << 31)])
        #expect(try DescriptorKey("\(Self.xpub)/*").keySource == nil)
    }

    @Test func hardenedStepsNeedThePrivateKey() throws {
        let key = try DescriptorKey("\(Self.xpub)/3h/*").derived(at: 0)
        #expect(throws: DescriptorError.hardenedDerivationNeedsPrivateKey) { try key.resolved() }
        let descriptor = try Descriptor(parsing: "wsh(pk(\(Self.xpub)/3h/*))").derived(at: 0)
        #expect(descriptor.outputScript == nil)
        let secret = try DescriptorKey("\(Self.xprv)/3h/*h").derived(at: 7)
        #expect(secret.description == "\(Self.xprv)/3h/7h")
        #expect(try secret.resolved() == secret.secretKey.map { PublicKey($0) })
    }

    // MARK: Miniscript

    @Test func miniscriptWithExtendedKeys() throws {
        let master = try ExtendedKey(seed: [UInt8](repeating: 7, count: 32))
        let a = "[\(master.fingerprint)/48'/0'/0'/2']\(master.serialized)/48h/0h/0h/2h/<0;1>/*"
        let b = "\(try master.derived(at: 9, hardened: true).serialized)/<0;1>/*"
        let descriptor = try Descriptor(parsing: "wsh(and_v(v:pk(\(a)),or_d(pk(\(b)),older(144))))")
        #expect(descriptor.keys.count == 2)
        guard case .wsh(let template) = descriptor else {
            Issue.record()
            return
        }
        #expect(template.miniscript == nil)
        // Keys print as `DescriptorKey` prints them: every hardened step of `a` with `'`.
        #expect(template.description.contains("/48'/0'/0'/2'/<0;1>/*"))

        let change = descriptor.singlePathDescriptors[1].derived(at: 3)
        guard case .wsh(let derived) = change, let miniscript = derived.miniscript else {
            Issue.record()
            return
        }
        let keys = change.keys.compactMap { (try? $0.resolved()) ?? nil }
        #expect(keys.count == 2)
        #expect(miniscript.description == "and_v(v:pk(\(keys[0].data.hex)),or_d(pk(\(keys[1].data.hex)),older(144)))")
        // A real spend, signed with the derived private keys.
        let secrets = change.keys.compactMap(\.secretKey)
        #expect(secrets.count == 2)
        _ = try DescriptorTests.spend(change, signers: secrets)
        _ = try DescriptorTests.spend(change, signers: [secrets[0]], sequence: 144)

        let taproot = try Descriptor(parsing: "tr(\(b),{pk(\(a)),and_v(v:pk(\(b)),older(144))})")
        let leaves = taproot.singlePathDescriptors[0].derived(at: 11)
        #expect(leaves.tapLeaves.count == 2)
        _ = try DescriptorTests.spend(leaves, signers: [try #require(leaves.keys[1].secretKey)])
    }
}
