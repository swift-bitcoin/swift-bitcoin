public import struct BitcoinBase.Script
public import struct BitcoinBase.TapLeafHash
public import enum BitcoinBase.TapscriptTree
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
        ///   - leafHash: The hash of the leaf it signs for.
        public init(key: PublicKey, leafHash: TapLeafHash) {
            self.key = key
            self.leafHash = leafHash
        }

        /// The x-only key that signs, as a public key with an even Y coordinate.
        public let key: PublicKey
        /// The hash of the leaf the signature is for.
        public let leafHash: TapLeafHash
    }

    /// The BIP32 origin of an x-only key, with the leaves of the script tree that it's used in.
    ///
    /// The values of ``Input/tapDerivationPaths`` and ``Output/tapDerivationPaths``
    /// (`PSBT_IN_TAP_BIP32_DERIVATION`, `PSBT_OUT_TAP_BIP32_DERIVATION`).
    public struct TapKeySource: Equatable, Sendable {
        /// Creates the origin of an x-only key.
        ///
        /// - Parameters:
        ///   - leafHashes: The hashes of the leaves the key is used in.
        ///   - path: The master key fingerprint and derivation path of the key.
        public init(leafHashes: [TapLeafHash], path: DerivationPath) {
            self.leafHashes = leafHashes
            self.path = path
        }

        /// The hashes of the leaves the key is used in; empty for an internal key used in no leaf.
        public let leafHashes: [TapLeafHash]
        /// The master key fingerprint and derivation path of the key.
        public let path: DerivationPath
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
    /// larger than what is left is invalid, and is never converted to an `Int` that could overflow. As in Bitcoin
    /// Core, one written in more bytes than its value needs is invalid too.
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
        // The smallest value each width is needed for.
        let minimum: UInt64 =
            switch width {
            case 2: 0xfd
            case 4: UInt64(UInt16.max) + 1
            default: UInt64(UInt32.max) + 1
            }
        guard value >= minimum, value <= UInt64(bytes.count) else { return nil }
        return Int(value)
    }

    static func encode(_ source: TapKeySource) -> [UInt8] {
        compactSize(source.leafHashes.count) + source.leafHashes.flatMap(\.bytes) + source.path.data
    }

    static func decodeTapKeySource(_ data: [UInt8]) -> TapKeySource? {
        var bytes = data[...]
        guard let count = readCompactSize(&bytes), bytes.count >= 32 * count + 4 else { return nil }
        let hashes = (0..<count).map { TapLeafHash(bytes.dropFirst(32 * $0).prefix(32))! }
        let rest = Array(bytes.dropFirst(32 * count))
        guard rest.count.isMultiple(of: 4), let path = try? DerivationPath(rest) else { return nil }
        return TapKeySource(leafHashes: hashes, path: path)
    }

    /// The leaves of `tree` with their depths, in depth-first order, as `PSBT_OUT_TAP_TREE` lists them.
    package static func leavesWithDepths(_ tree: TapscriptTree) -> [(depth: Int, leaf: TapscriptTree.Leaf)] {
        var result = [(depth: Int, leaf: TapscriptTree.Leaf)]()
        var pending = [(tree, 0)]
        while let (node, depth) = pending.popLast() {
            switch node {
            case .leaf(let leaf): result.append((depth, leaf))
            case .branch(let left, let right): pending += [(right, depth + 1), (left, depth + 1)]
            }
        }
        return result
    }

    static func encode(_ tree: TapscriptTree) -> [UInt8] {
        leavesWithDepths(tree).flatMap { depth, leaf in
            [UInt8(depth), UInt8(leaf.version)] + compactSize(leaf.script.data.count) + leaf.script.data
        }
    }

    static func decodeTapTree(_ data: [UInt8]) -> TapscriptTree? {
        var bytes = data[...]
        var leaves = [(depth: Int, leaf: TapscriptTree.Leaf)]()
        while !bytes.isEmpty {
            guard bytes.count >= 2 else { return nil }
            let depth = Int(bytes.removeFirst())
            let version = Int(bytes.removeFirst())
            guard depth <= 128, let length = readCompactSize(&bytes), bytes.count >= length,
                let script = try? Script(Array(bytes.prefix(length))),
                let leaf = TapscriptTree.Leaf(script, version: version)
            else { return nil }
            bytes = bytes.dropFirst(length)
            leaves.append((depth, leaf))
        }
        return tree(leaves)
    }

    /// The tree whose leaves, in depth-first order, are at `depths`, or `nil` if the depths don't make a whole
    /// tree.
    static func tree(_ leaves: [(depth: Int, leaf: TapscriptTree.Leaf)]) -> TapscriptTree? {
        guard isTree(leaves.map(\.depth)) else { return nil }
        var remaining = leaves[...]
        return tree(&remaining, depth: 0)
    }

    /// The subtree at `depth` whose leaves, at their depths, start `leaves`, which it removes; the depths make a
    /// whole tree, as ``isTree(_:)`` checks.
    private static func tree(_ leaves: inout ArraySlice<(depth: Int, leaf: TapscriptTree.Leaf)>, depth: Int)
        -> TapscriptTree
    {
        let first = leaves[leaves.startIndex]
        if first.depth == depth {
            leaves.removeFirst()
            return .leaf(first.leaf)
        }
        let left = tree(&leaves, depth: depth + 1)
        let right = tree(&leaves, depth: depth + 1)
        return .branch(left, right)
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
