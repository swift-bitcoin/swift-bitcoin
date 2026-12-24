import BitcoinBase
import BitcoinCrypto
import BitcoinWallet
import Testing

/// The edges of the wallet API: errors instead of crashes, and text forms.
struct WalletAPITests {
    static let master = try! ExtendedKey(seed: [UInt8](repeating: 1, count: 32))

    @Test func extendedKeyDerivation() throws {
        let master = Self.master
        #expect(master.isPrivate && master.depth == 0 && master.index == 0)
        let child = try master.derived(at: 7, hardened: true)
        #expect(child.index == 7 | 1 << 31 && child.depth == 1 && child.parentFingerprint == master.fingerprint)
        let xpub = master.neutered
        #expect(!xpub.isPrivate && xpub.publicKey == master.publicKey && xpub.secretKey == nil)
        #expect(xpub.neutered == xpub)
        #expect(throws: ExtendedKeyError.hardenedDerivationNeedsSecretKey) {
            _ = try xpub.derived(at: 0, hardened: true)
        }
        #expect(try xpub.derived(at: 3) == master.derived(at: 3).neutered)
        #expect(try ExtendedKey(xpub.serialized) == xpub)
        #expect(throws: ExtendedKeyError.invalidSeed) { _ = try ExtendedKey(seed: [1, 2, 3]) }
    }

    @Test func derivationPathText() throws {
        let fingerprint = try #require(Fingerprint("d34db33f"))
        let path = DerivationPath(fingerprint: fingerprint, steps: [.hardened(84), .hardened(0), .hardened(0), 0, 5])
        #expect(path.description == "d34db33f/84h/0h/0h/0/5")
        #expect(DerivationPath("d34db33f/84'/0h/0'/0/5") == path)
        #expect(DerivationPath("d34db33f") == DerivationPath(fingerprint: fingerprint))
        #expect(path.steps.map(\.isHardened) == [true, true, true, false, false])
        for invalid in ["", "d34db33", "d34db33f/", "d34db33f/84x", "d34db33f/2147483648", "d34db33f/-1", "m/84h"] {
            #expect(DerivationPath(invalid) == nil, "\(invalid)")
        }
    }

    @Test func wif() throws {
        let secretKey = try #require(SecretKey([UInt8](repeating: 1, count: 32)))
        let uncompressed = SecretKey.WIF(secretKey, isCompressed: false)
        #expect(uncompressed.serialized.hasPrefix("5"))
        #expect(SecretKey.WIF(uncompressed.serialized) == uncompressed)
        let testnet = SecretKey.WIF(secretKey, mainnet: false)
        #expect(testnet.serialized.hasPrefix("c"))
        #expect(SecretKey.WIF(testnet.serialized) == testnet)
        #expect(SecretKey.WIF("not a key") == nil)
        #expect(SecretKey(wif: LegacyAddress(secretKey).description) == nil)
    }

    @Test func signerErrors() throws {
        let key = SecretKey()
        let fund = Transaction(
            ins: [.init(outpoint: .coinbase)],
            outs: [SegwitAddress(key).out(100), .init(value: 100, script: [.constant(1)])])
        let spend = Transaction(
            ins: [.init(outpoint: fund.outpoint(0)), .init(outpoint: fund.outpoint(1))], outs: [.init(value: 150)])
        var signer = TransactionSigner(tx: spend, prevouts: fund.outs)
        #expect(throws: TransactionSignerError.unsupportedScript) { try signer.sign(input: 1, with: key) }
        #expect(throws: TransactionSignerError.unsupportedScript) { try signer.sign(input: 0, with: SecretKey()) }
        #expect(throws: TransactionSignerError.signatureHash(.inputOutOfRange)) { try signer.sign(input: 2, with: key) }
        signer.sighashType = nil
        #expect(throws: TransactionSignerError.missingSighashType) { try signer.sign(input: 0, with: key) }
        signer.sighashType = .all
        try signer.sign(input: 0, with: key)
        var short = TransactionSigner(tx: spend, prevouts: [fund.outs[0]])
        #expect(throws: TransactionSignerError.signatureHash(.prevoutsMismatch)) { try short.sign(input: 1, with: key) }
    }

    @Test func descriptorEdges() throws {
        let key = DescriptorKey(SecretKey().publicKey)
        #expect(Descriptor.multisig(required: 300, keys: [key]).outputScript == nil)
        #expect(Descriptor.multisig(required: 0, keys: [key]).outputScript == nil)
        #expect(Descriptor.multisig(required: 1, keys: [key]).outputScript != nil)
        #expect(Descriptor.checksum("wpkh(é)") == nil)
        guard case .segwit = Descriptor.wpkh(key).address(network: .testnet) else {
            Issue.record("wpkh() has a segwit address")
            return
        }
        guard case .taproot(let address) = Descriptor.tr(internalKey: key, tree: nil).address(network: .signet) else {
            Issue.record("tr() has a taproot address")
            return
        }
        #expect(address.network == .signet)
    }

    /// The example of the module's overview.
    @Test func overviewExample() throws {
        let phrase = MnemonicPhrase(wordCount: 24)
        let master = try ExtendedKey(seed: phrase.seed())
        let account = try master.derived(at: 84, hardened: true).derived(at: 0, hardened: true)
            .derived(at: 0, hardened: true)
        let origin = DerivationPath(
            fingerprint: master.fingerprint, steps: [.hardened(84), .hardened(0), .hardened(0)])
        let descriptor = try Descriptor(parsing: "wpkh([\(origin)]\(account.neutered.serialized)/0/*)")
        let key = try #require(descriptor.derived(at: 0).keys.first)
        #expect(key.keySource?.description == "\(origin)/0/0")
        #expect(
            try key.resolved()
                == master.derived(at: 84, hardened: true).derived(at: 0, hardened: true)
                .derived(at: 0, hardened: true).derived(at: 0).derived(at: 0).publicKey)
    }
}
