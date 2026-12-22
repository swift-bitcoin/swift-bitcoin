public import struct BitcoinBase.Script
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinWallet.DerivationPath

// Taproot fields (BIP371).
extension PartiallySignedTransaction {
    /// The key of a taproot script-path signature: the key that signs and the leaf it signs for.
    ///
    /// The keys of ``Input/tapScriptSignatures`` (`PSBT_IN_TAP_SCRIPT_SIG`).
    public struct TapScriptSignatureKey: Hashable, Sendable {
        /// Creates the key of a script-path signature.
        ///
        /// - Parameters:
        ///   - key: The x-only key that signs, as a public key with an even Y coordinate.
        ///   - leafHash: The 32-byte hash of the leaf it signs for.
        public init(key: PublicKey, leafHash: [UInt8]) {
            self.key = key
            self.leafHash = leafHash
        }

        /// The x-only key that signs, as a public key with an even Y coordinate.
        public let key: PublicKey
        /// The 32-byte hash of the leaf the signature is for.
        public let leafHash: [UInt8]
    }

    /// A leaf of a taproot output's script tree that an input may spend: its script and leaf version.
    ///
    /// The values of ``Input/tapLeafScripts`` (`PSBT_IN_TAP_LEAF_SCRIPT`), by the control block that proves the
    /// leaf is in the tree.
    public struct TapLeafScript: Equatable, Sendable {
        /// Creates a leaf script.
        ///
        /// - Parameters:
        ///   - script: The leaf's script.
        ///   - leafVersion: The leaf's version: `0xc0` for tapscript.
        public init(script: Script, leafVersion: UInt8 = 0xc0) {
            self.script = script
            self.leafVersion = leafVersion
        }

        /// The leaf's script.
        public let script: Script
        /// The leaf's version: `0xc0` for tapscript.
        public let leafVersion: UInt8
    }

    /// The BIP32 origin of an x-only key, with the leaves of the script tree that it's used in.
    ///
    /// The values of ``Input/tapDerivationPaths`` and ``Output/tapDerivationPaths``
    /// (`PSBT_IN_TAP_BIP32_DERIVATION`, `PSBT_OUT_TAP_BIP32_DERIVATION`).
    public struct TapKeySource: Equatable, Sendable {
        /// Creates the origin of an x-only key.
        ///
        /// - Parameters:
        ///   - leafHashes: The 32-byte hashes of the leaves the key is used in.
        ///   - path: The master key fingerprint and derivation path of the key.
        public init(leafHashes: [[UInt8]], path: DerivationPath) {
            self.leafHashes = leafHashes
            self.path = path
        }

        /// The 32-byte hashes of the leaves the key is used in; empty for an internal key used in no leaf.
        public let leafHashes: [[UInt8]]
        /// The master key fingerprint and derivation path of the key.
        public let path: DerivationPath
    }

    /// A leaf of a taproot output's script tree, with its depth in the tree.
    ///
    /// The elements of ``Output/tapTree`` (`PSBT_OUT_TAP_TREE`), in depth-first order: the depths of the leaves
    /// describe the shape of the tree.
    public struct TapTreeLeaf: Equatable, Sendable {
        /// Creates a leaf of a script tree.
        ///
        /// - Parameters:
        ///   - depth: The leaf's depth in the tree, 0 for a tree of one leaf.
        ///   - leafVersion: The leaf's version: `0xc0` for tapscript.
        ///   - script: The leaf's script.
        /// - Precondition: `depth` is from 0 to 128, the depths BIP341 allows.
        public init(depth: Int, leafVersion: UInt8 = 0xc0, script: Script) {
            precondition((0...128).contains(depth), "BIP341 script trees are at most 128 levels deep.")
            self.depth = depth
            self.leafVersion = leafVersion
            self.script = script
        }

        /// The leaf's depth in the tree, 0 for a tree of one leaf.
        public let depth: Int
        /// The leaf's version: `0xc0` for tapscript.
        public let leafVersion: UInt8
        /// The leaf's script.
        public let script: Script
    }
}

// MARK: Encoding

extension PartiallySignedTransaction {
    static func compactSize(_ n: Int) -> [UInt8] {
        switch n {
        case ..<0xfd: [UInt8(n)]
        case ...0xffff: [0xfd] + (0..<2).map { UInt8(truncatingIfNeeded: n >> (8 * $0)) }
        default: [0xfe] + (0..<4).map { UInt8(truncatingIfNeeded: n >> (8 * $0)) }
        }
    }

    /// Reads a compact size at the start of `bytes`, which it removes.
    ///
    /// Every compact size in these fields counts bytes, or items of at least a byte, that follow it: one that is
    /// larger than what is left is invalid, and is never converted to an `Int` that could overflow.
    static func readCompactSize(_ bytes: inout ArraySlice<UInt8>) -> Int? {
        guard let first = bytes.popFirst() else { return nil }
        let width =
            switch first {
            case 0xfd: 2
            case 0xfe: 4
            case 0xff: 8
            default: 0
            }
        guard width > 0 else { return first <= bytes.count ? Int(first) : nil }
        guard bytes.count >= width else { return nil }
        let value = bytes.prefix(width).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        bytes = bytes.dropFirst(width)
        guard value <= UInt64(bytes.count) else { return nil }
        return Int(value)
    }

    /// A Schnorr signature with an optional sighash byte, which isn't `SIGHASH_DEFAULT` when present.
    static func isTaprootSignature(_ data: [UInt8]) -> Bool {
        data.count == 64 || (data.count == 65 && data[64] != 0)
    }

    static func xOnlyKey(_ data: [UInt8]) -> PublicKey? {
        data.count == 32 ? PublicKey(xOnly: data) : nil
    }

    static func encode(_ source: TapKeySource) -> [UInt8] {
        compactSize(source.leafHashes.count) + source.leafHashes.flatMap { $0 } + source.path.data
    }

    static func decodeTapKeySource(_ data: [UInt8]) -> TapKeySource? {
        var bytes = data[...]
        guard let count = readCompactSize(&bytes), bytes.count >= 32 * count + 4 else { return nil }
        let hashes = (0..<count).map { Array(bytes.dropFirst(32 * $0).prefix(32)) }
        let rest = Array(bytes.dropFirst(32 * count))
        guard rest.count.isMultiple(of: 4), let path = try? DerivationPath(rest) else { return nil }
        return TapKeySource(leafHashes: hashes, path: path)
    }

    static func encode(_ tree: [TapTreeLeaf]) -> [UInt8] {
        tree.flatMap { leaf in
            [UInt8(leaf.depth), leaf.leafVersion] + compactSize(leaf.script.data.count) + leaf.script.data
        }
    }

    static func decodeTapTree(_ data: [UInt8]) -> [TapTreeLeaf]? {
        var bytes = data[...]
        var leaves = [TapTreeLeaf]()
        while !bytes.isEmpty {
            guard bytes.count >= 2 else { return nil }
            let depth = Int(bytes.removeFirst())
            let version = bytes.removeFirst()
            guard depth <= 128, version & 1 == 0, let length = readCompactSize(&bytes), bytes.count >= length,
                let script = try? Script(Array(bytes.prefix(length)))
            else { return nil }
            bytes = bytes.dropFirst(length)
            leaves.append(TapTreeLeaf(depth: depth, leafVersion: version, script: script))
        }
        return isTree(leaves.map(\.depth)) ? leaves : nil
    }

    /// Whether leaves at `depths`, in depth-first order, make a whole binary tree (BIP371's `PSBT_OUT_TAP_TREE`).
    ///
    /// The stack holds the depths of the subtrees still waiting for a right sibling, deepest last. A leaf can't be
    /// shallower than the last of them, since it's in that subtree's sibling; two subtrees at one depth make their
    /// parent. The tree is whole when only the root is left.
    static func isTree(_ depths: [Int]) -> Bool {
        var pending = [Int]()
        for leafDepth in depths {
            if let last = pending.last, leafDepth < last { return false }
            var depth = leafDepth
            while pending.last == depth {
                pending.removeLast()
                depth -= 1
                if depth < 0 { return false }
            }
            pending.append(depth)
        }
        return pending == [0]
    }
}
