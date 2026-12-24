import BitcoinCrypto

public import struct BitcoinBase.Script

/// An output script descriptor.
///
/// Analog to Bitcoin Core's output descriptors, see `doc/descriptors.md` in Bitcoin Core and [BIP380](https://github.com/bitcoin/bips/blob/master/bip-0380.mediawiki). Covers `pk(KEY)`, `pkh(KEY)`, `wpkh(KEY)`, `multi(…)`, `addr(A)`, `rawtr(KEY)` and `raw(H)`, and Miniscript descriptors: `wsh(MINISCRIPT)` ([BIP382](https://github.com/bitcoin/bips/blob/master/bip-0382.mediawiki)) and `tr(KEY)` or `tr(KEY,TREE)` ([BIP386](https://github.com/bitcoin/bips/blob/master/bip-0386.mediawiki)).
///
/// Keys are key expressions (``DescriptorKey``): hex or WIF keys, or extended keys with derivation steps, with
/// their origins. A descriptor whose keys end with a wildcard is *ranged*: it describes an output at every index,
/// which ``derived(at:)`` picks. One with a `/<0;1>` tuple describes several descriptors, ``singlePathDescriptors``.
/// The scripts, addresses and witnesses of a descriptor need every key to stand for a single public key.
public enum Descriptor: Equatable, Sendable {
    /// Pay-to-pubkey output: `pk(KEY)`.
    case pk(DescriptorKey)

    /// Pay-to-pubkey-hash output: `pkh(KEY)`.
    case pkh(DescriptorKey)

    /// Pay-to-witness-pubkey-hash output: `wpkh(KEY)`.
    case wpkh(DescriptorKey)

    /// An output whose script is only known through its address: `addr(A)` — public key hashes, script hashes and witness programs.
    case addr(String)

    /// Bare k-of-n multisig output: `multi(K_1,K_2,...)`.
    case multisig(required: Int, keys: [DescriptorKey])

    /// A raw taproot output: `rawtr(KEY)` with the output key, see [BIP394](https://github.com/bitcoin/bips/blob/master/bip-0394.mediawiki).
    case rawtr(DescriptorKey)

    /// Any other script: `raw(H)`.
    case raw([UInt8])

    /// Pay to witness script hash of a Miniscript expression: `wsh(MINISCRIPT)`.
    case wsh(DescriptorMiniscript)

    /// A taproot output, spendable with `internalKey` or any leaf of `tree`: `tr(KEY)` or `tr(KEY,TREE)`.
    case tr(internalKey: DescriptorKey, tree: TapTree?)

    /// Infers the descriptor of an output script. Analog to Bitcoin Core's `InferDescriptor()`.
    ///
    /// Output types which cannot be described without additional information — the public key behind a pay-to-pubkey-hash output, the redeem script behind a script hash — fall back to ``addr(_:)`` with the output's address, as Bitcoin Core does. Scripts with no inferable form fall back to ``raw(_:)``.
    public init(_ script: Script, network: WalletNetwork = .mainnet) {
        func key(_ data: [UInt8]) -> DescriptorKey { DescriptorKey(origin: nil, key: .publicKey(data)) }
        switch script.outputTemplate {
        case .payToPubkey(let publicKey):
            self = .pk(key(publicKey))
        case .payToPubkeyHash(let hash):
            self = .addr(LegacyAddress(hash: hash, isScript: false, network: network).description)
        case .payToScriptHash(let hash):
            self = .addr(LegacyAddress(hash: hash, isScript: true, network: network).description)
        case .payToWitnessPubkeyHash(let hash):
            self = .addr(try! SegwitAddressEncoder(hrp: network.bech32HRP, version: 0).encode(hash))
        case .payToTaproot(let outputKey):
            self = .rawtr(key(outputKey))
        case .payToMultisig(let threshold, let keys):
            self = .multisig(required: threshold, keys: keys.map(key))
        default:
            self = .raw([UInt8](script.data))
        }
    }

    /// The descriptor without its checksum suffix.
    public var body: String {
        switch self {
        case .pk(let key): "pk(\(key))"
        case .pkh(let key): "pkh(\(key))"
        case .wpkh(let key): "wpkh(\(key))"
        case .addr(let address): "addr(\(address))"
        case .multisig(let required, let keys): "multi(\(required),\(keys.map(\.description).joined(separator: ",")))"
        case .rawtr(let outputKey): "rawtr(\(outputKey))"
        case .raw(let script): "raw(\(script.hex))"
        case .wsh(let miniscript): "wsh(\(miniscript))"
        case .tr(let internalKey, let tree): if let tree { "tr(\(internalKey),\(tree))" } else { "tr(\(internalKey))" }
        }
    }

    // MARK: Keys

    /// The key expressions, in the order they appear.
    public var keys: [DescriptorKey] {
        switch self {
        case .pk(let key), .pkh(let key), .wpkh(let key), .rawtr(let key): [key]
        case .multisig(_, let keys): keys
        case .addr, .raw: []
        case .wsh(let miniscript): miniscript.keys
        case .tr(let internalKey, let tree): [internalKey] + (tree?.leaves.flatMap(\.keys) ?? [])
        }
    }

    /// Whether some key ends with a wildcard: the descriptor describes an output at every index.
    public var isRanged: Bool { keys.contains(where: \.isRanged) }

    /// Whether some key has a `/<NUM;NUM;…>` tuple.
    public var isMultipath: Bool { keys.contains(where: \.isMultipath) }

    /// The descriptors a multipath descriptor stands for, one for each value of its tuples
    /// ([BIP389](https://github.com/bitcoin/bips/blob/master/bip-0389.mediawiki)): for `/<0;1>`, the receiving
    /// descriptor and the change descriptor. A descriptor without tuples stands for itself.
    public var singlePathDescriptors: [Descriptor] {
        guard let count = keys.lazy.compactMap(\.multipathCount).first else { return [self] }
        // Parsing checked that every tuple has `count` values, and keys keep their placement.
        return (0..<count).map { i in try! mappingKeys { $0.isMultipath ? $0.singlePathKeys[i] : $0 } }
    }

    /// The descriptor at `index` of a ranged descriptor: each ranged key replaced by its child at `index`. A
    /// descriptor that isn't ranged is returned as is.
    ///
    /// - Precondition: The descriptor isn't multipath (choose one of ``singlePathDescriptors``), and `index` is
    ///   below 2³¹.
    public func derived(at index: Int) -> Descriptor {
        precondition(!isMultipath, "Use singlePathDescriptors to choose a path first")
        // Derived keys keep their placement.
        return try! mappingKeys { $0.derived(at: index) }
    }

    /// The descriptor with every key replaced by `transform`'s result.
    func mappingKeys(_ transform: (DescriptorKey) -> DescriptorKey) throws(DescriptorError) -> Descriptor {
        switch self {
        case .pk(let key): .pk(transform(key))
        case .pkh(let key): .pkh(transform(key))
        case .wpkh(let key): .wpkh(transform(key))
        case .rawtr(let key): .rawtr(transform(key))
        case .multisig(let required, let keys): .multisig(required: required, keys: keys.map(transform))
        case .addr, .raw: self
        case .wsh(let miniscript): .wsh(try miniscript.mappingKeys(transform))
        case .tr(let internalKey, let tree):
            .tr(
                internalKey: transform(internalKey),
                tree: try tree?.mappingLeaves { m throws(DescriptorError) in try m.mappingKeys(transform) })
        }
    }

    /// The descriptor string including its checksum, as Bitcoin Core renders it, i.e. `…#checksum`.
    public var description: String {
        // Keys, hex and addresses only use characters of the descriptor character set.
        body + "#" + (Self.checksum(body) ?? "")
    }

    /// The 8-character checksum Bitcoin Core appends to descriptor strings, see `DescriptorChecksum` in Bitcoin Core's `script/descriptor.cpp`.
    ///
    /// Protects against typos and copy-paste errors: up to 4 errors are always detected in descriptors of up to 501 characters.
    ///
    /// - Returns: The checksum, or `nil` if `descriptor` has a character outside the descriptor character set.
    public static func checksum(_ descriptor: String) -> String? {
        let inputCharset =
            "0123456789()[],'/*abcdefgh@:$%{}"
            + "IJKLMNOPQRSTUVWXYZ&+-.;<=>?!^_|~"
            + "ijklmnopqrstuvwxyzABCDEFGH`#\"\\ "
        let checksumCharset = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"

        func polyMod(_ c: UInt64, _ value: Int) -> UInt64 {
            let c0 = c >> 35
            var c = ((c & 0x7_ffff_ffff) << 5) ^ UInt64(value)
            if c0 & 1 != 0 { c ^= 0xf5_dee5_1989 }
            if c0 & 2 != 0 { c ^= 0xa9_fdca_3312 }
            if c0 & 4 != 0 { c ^= 0x1b_ab10_e32d }
            if c0 & 8 != 0 { c ^= 0x37_06b1_677a }
            if c0 & 16 != 0 { c ^= 0x64_4d62_6ffd }
            return c
        }

        var c = UInt64(1)
        var cls = 0
        var clscount = 0
        for ch in descriptor {
            guard let pos = inputCharset.firstIndex(of: ch)?.utf16Offset(in: inputCharset) else {
                return nil
            }
            // Emit a symbol for the position inside the group, for every character.
            c = polyMod(c, pos & 31)
            // Accumulate the group numbers.
            cls = cls * 3 + (pos >> 5)
            clscount += 1
            if clscount == 3 {
                // Emit an extra symbol representing the group numbers, for every 3 characters.
                c = polyMod(c, cls)
                cls = 0
                clscount = 0
            }
        }
        if clscount > 0 { c = polyMod(c, cls) }
        // Shift further to determine the checksum.
        for _ in 0..<8 { c = polyMod(c, 0) }
        // Prevent appending zeroes from not affecting the checksum.
        c ^= 1
        var ret = ""
        for j in 0..<8 {
            let index = checksumCharset.index(checksumCharset.startIndex, offsetBy: Int((c >> (5 * (7 - j))) & 31))
            ret.append(checksumCharset[index])
        }
        return ret
    }
}
