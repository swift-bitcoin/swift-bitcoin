import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
import BitcoinWallet
import Testing

struct DescriptorTests {
    static let bipKey = "03a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd"
    static let bipXOnlyKey = "a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd"

    /// BIP382 and BIP386 test vectors with hex keys.
    @Test(arguments: [
        ("wsh(pkh(\(bipKey)))", "0020338e023079b91c58571b20e602d7805fb808c22473cbc391a41b1bd3a192e75b"),
        ("wsh(pk(\(bipKey)))", "00202e271faa2325c199d25d22e1ead982e45b64eeb4f31e73dbdf41bd4b5fec23fa"),
        ("tr(\(bipXOnlyKey))", "512077aab6e066f8a7419c5ab714c12c67d25007ed55a43cadcacb4d7a970a093f11"),
        // A compressed key stands for its x-only key, as in Bitcoin Core, in leaves and `rawtr()` too.
        ("tr(\(bipKey))", "512077aab6e066f8a7419c5ab714c12c67d25007ed55a43cadcacb4d7a970a093f11"),
        ("rawtr(\(bipKey))", "5120a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd"),
        (
            "tr(\(bipXOnlyKey),pk(669b8afcec803a0d323e9a17f3ea8e68e8abe5a278020a929adbec52421adbd0))",
            "512017cf18db381d836d8923b1bdb246cfcd818da1a9f0e6e7907f187f0b2f937754"
        ),
        (
            "tr(\(bipXOnlyKey),pk(02669b8afcec803a0d323e9a17f3ea8e68e8abe5a278020a929adbec52421adbd0))",
            "512017cf18db381d836d8923b1bdb246cfcd818da1a9f0e6e7907f187f0b2f937754"
        ),
    ])
    func outputScripts(_ descriptor: String, _ script: String) throws {
        let parsed = try Descriptor(parsing: descriptor)
        #expect(parsed.outputScript?.data.hex == script)
        // The description parses back to the same descriptor, checksum included.
        #expect(try Descriptor(parsing: parsed.description) == parsed)
    }

    /// BIP382 and BIP386 invalid vectors with hex keys.
    @Test(arguments: [
        "tr(04a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd5b8dec5235a0fa8722476c7709c02559e3aa73aa03918ba2d492eea75abea235)",
        "wsh(tr(a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd))",
        "sh(tr(a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd))",
        "wsh(pk(04a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd5b8dec5235a0fa8722476c7709c02559e3aa73aa03918ba2d492eea75abea235))",
        "wsh(wpkh(03a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd))",
        "wsh(wsh(pkh(03a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd)))",
        "wsh(03a34b99f22c790c4e36b2b3c2c35a36db06226e41c692fc82b8b56ac1c540c5bd)",
        // P2WSH-only fragments are refused in Tapscript.
        "tr(\(bipXOnlyKey),multi(1,\(bipXOnlyKey)))",
        // Not well-formed trees.
        "tr(\(bipXOnlyKey),{pk(\(bipXOnlyKey))})",
        "tr(\(bipXOnlyKey),{pk(\(bipXOnlyKey)),pk(\(bipXOnlyKey)),pk(\(bipXOnlyKey))})",
    ])
    func invalid(_ descriptor: String) {
        #expect(throws: DescriptorError.self) { try Descriptor(parsing: descriptor) }
    }

    /// BIP380 checksum vectors.
    @Test func checksums() throws {
        #expect(try Descriptor(parsing: "raw(deadbeef)#89f8spxm") == .raw([0xde, 0xad, 0xbe, 0xef]))
        #expect(try Descriptor(parsing: "raw(deadbeef)") == .raw([0xde, 0xad, 0xbe, 0xef]))
        for invalid in [
            "raw(deadbeef)#", "raw(deadbeef)#89f8spxmx", "raw(deadbeef)#89f8spx", "raw(deedbeef)#89f8spxm",
            "raw(deedbeef)##9f8spxm",
        ] {
            #expect(throws: DescriptorError.invalidChecksum, "\(invalid)") { try Descriptor(parsing: invalid) }
        }
        #expect(throws: DescriptorError.self) { try Descriptor(parsing: "raw(Ü)#00000000") }
        #expect(throws: DescriptorError.invalidCharacter) { try Descriptor(parsing: "raw(Ü)") }
    }

    @Test func treesKeepTheirShape() throws {
        let keys = (0..<3).map { _ in SecretKey().publicKey.xOnlyData.hex }
        let descriptor = try Descriptor(
            parsing: "tr(\(Self.bipXOnlyKey),{pk(\(keys[0])),{pk(\(keys[1])),pk(\(keys[2]))}})")
        #expect(descriptor.tapLeaves.map { "\($0.miniscript)" } == keys.map { "pk(\($0))" })
        // Depth 1, then 2 and 2: a 32-byte hash per level after the control byte and internal key.
        #expect(descriptor.tapLeaves.map(\.controlBlock.serialized.count) == [33 + 32, 33 + 64, 33 + 64])
        #expect(descriptor.address(network: .regtest)?.description.hasPrefix("bcrt1p") == true)
        #expect(
            try Descriptor(parsing: "wsh(pk(\(Self.bipKey)))").address()?.description
                == SegwitAddress(Script([.pushBytes([UInt8](hex: Self.bipKey)!), .checkSig])).description)
    }

    // MARK: Spending

    static let secrets = (0..<4).map { _ in SecretKey() }

    /// Spends `descriptor`'s output with signatures from `signers` and checks the transaction verifies; returns the
    /// witness.
    @discardableResult
    static func spend(_ descriptor: Descriptor, signers: [SecretKey], sequence: UInt32 = 0xffff_fffe) throws
        -> [[UInt8]]
    {
        let prevout = TransactionOutput(value: 100_000, script: try #require(descriptor.outputScript))
        let funding = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])
        var tx = Transaction(
            version: .v2,
            ins: [.init(outpoint: funding.outpoint(0), sequence: Transaction.Input.Sequence(rawValue32: sequence))],
            outs: [.init(value: 90_000, script: prevout.script)])
        let witness: [[UInt8]]
        if case .wsh(let miniscript) = descriptor {
            let script = Script(try #require(miniscript.miniscript).compiled)
            let sighash = try tx.segwitSignatureHash(
                input: 0, sighashType: .all, scriptCode: script, prevout: prevout
            )
            var signatures = [PublicKey: [UInt8]]()
            for secret in signers {
                signatures[secret.publicKey] =
                    ECDSASignature.Extended(secret.ecdsaSignature(forHash: sighash), sighashType: .all).serialized
            }
            witness = try descriptor.witness(using: Satisfier(signatures: signatures, sequence: tx.ins[0].sequence))
        } else {
            // Tapscript signatures commit to the leaf.
            let unsigned = tx
            witness = try descriptor.witness { leaf in
                let sighash = try! unsigned.taprootSignatureHash(
                    input: 0, prevouts: [prevout], tapscriptExtension: .init(tapLeafHash: leaf.leafHash)
                )
                var signatures = [PublicKey: [UInt8]]()
                for secret in signers {
                    signatures[secret.publicKey] =
                        SchnorrSignature.Extended(
                            secret.schnorrSignature(forHash: sighash)
                        ).serialized
                }
                return Satisfier(signatures: signatures, sequence: tx.ins[0].sequence)
            }
        }
        tx.ins[0].witness = .init(witness)
        #expect(throws: Never.self, "\(descriptor)") { try tx.verifyScripts(prevouts: [prevout]) }
        // The witness, with its element count, fits the estimate.
        let size = 1 + witness.reduce(0) { $0 + ($1.count < 0xfd ? 1 : 3) + $1.count }
        #expect(size <= descriptor.maxWitnessSize ?? 0)
        return witness
    }

    @Test func spendsWSH() throws {
        let k = Self.secrets.map { $0.publicKey.compressedData!.hex }
        let descriptor = try Descriptor(parsing: "wsh(or_d(multi(2,\(k[0]),\(k[1])),and_v(v:pk(\(k[2])),older(144))))")
        try Self.spend(descriptor, signers: [Self.secrets[0], Self.secrets[1]])
        try Self.spend(descriptor, signers: [Self.secrets[2]], sequence: 144)
        #expect(throws: SatisfactionError.unavailable) { try Self.spend(descriptor, signers: [Self.secrets[2]]) }
    }

    @Test func spendsTaprootScriptPaths() throws {
        let k = Self.secrets.map { $0.publicKey.xOnlyData.hex }
        // The internal key is a leaf key too, but only script paths are spent here.
        let descriptor = try Descriptor(
            parsing: "tr(\(k[3]),{multi_a(2,\(k[0]),\(k[1])),{and_v(v:pk(\(k[2])),older(144)),pk(\(k[3]))}})")
        let multi = try Self.spend(descriptor, signers: [Self.secrets[0], Self.secrets[1]])
        #expect(multi.count == 2 + 2)
        try Self.spend(descriptor, signers: [Self.secrets[2]], sequence: 144)
        // With every key, the smallest witness wins: the single-signature leaf.
        let smallest = try Self.spend(descriptor, signers: Self.secrets)
        #expect(smallest.count == 1 + 2)
        #expect(throws: SatisfactionError.unavailable) { try Self.spend(descriptor, signers: [Self.secrets[2]]) }
    }

    // MARK: Other descriptors

    /// The descriptors inferred from output scripts parse back to themselves and give the same script.
    @Test func inferredDescriptorsRoundTrip() throws {
        let keys = (0..<2).map { _ in SecretKey().publicKey }
        for script in [
            Script.payToPubkey(keys[0]), .payToMultisig(1, of: keys[0], keys[1])!, .payToPubkeyHash(keys[0]),
            .payToTaproot(internalKey: SecretKey().xOnlyPublicKey), .dataCarrier("hello"),
        ] {
            let inferred = Descriptor(script)
            let parsed = try Descriptor(parsing: inferred.description)
            #expect(parsed == inferred)
            #expect(parsed.outputScript == script, "\(inferred)")
            #expect(parsed.maxWitnessSize == nil)
            #expect(throws: SatisfactionError.unavailable) { try parsed.witness(using: Satisfier()) }
        }
        #expect(Descriptor(.payToPubkeyHash(keys[0])).address() != nil)
        #expect(Descriptor(.payToPubkey(keys[0])).address() == nil)
    }

    @Test(arguments: [
        ("pk(00)", DescriptorError.invalidKey), ("multi(3,\(bipKey),\(bipKey))", .invalidSyntax),
        ("multi(1,00)", .invalidKey), ("addr(bc1notanaddress)", .invalidAddress), ("raw(abc)", .invalidSyntax),
        ("wsh(pk(\(bipKey)),pk(\(bipKey)))", .invalidSyntax), ("pk(\(bipKey)", .invalidSyntax),
        ("tr(\(bipXOnlyKey),pk(\(bipXOnlyKey)),pk(\(bipXOnlyKey)))", .invalidSyntax), ("sh(\(bipKey))", .invalidSyntax),
        // rust-miniscript's extension isn't part of descriptors.
        ("wsh(expr_raw_pkh(\(String(repeating: "ab", count: 20))))", .invalidMiniscript(.rawKeyHashNotAllowed)),
    ])
    func invalidArguments(_ descriptor: String, _ error: DescriptorError) {
        #expect(throws: error) { try Descriptor(parsing: descriptor) }
    }

    @Test func treeDepthIsLimited() throws {
        let leaf = "pk(\(Self.bipXOnlyKey))"
        func tree(_ depth: Int) -> String { depth == 0 ? leaf : "{\(tree(depth - 1)),\(leaf)}" }
        #expect(try Descriptor(parsing: "tr(\(Self.bipXOnlyKey),\(tree(128)))").tapLeaves.count == 129)
        #expect(throws: DescriptorError.treeTooDeep) { try Descriptor(parsing: "tr(\(Self.bipXOnlyKey),\(tree(129)))") }
    }

    /// One satisfier for every leaf is enough to estimate: signatures here are placeholders.
    @Test func oneSatisfierForEveryLeaf() throws {
        let keys = (0..<2).map { _ in SecretKey().publicKey }
        let descriptor = try Descriptor(
            parsing: "tr(\(Self.bipXOnlyKey),{pk(\(keys[0].xOnlyData.hex)),pk(\(keys[1].xOnlyData.hex))})")
        let witness = try descriptor.witness(using: Satisfier(signatures: [keys[1]: [1]]))
        #expect(witness == [[1], descriptor.tapLeaves[1].script.data, descriptor.tapLeaves[1].controlBlock.serialized])
    }
}
