public import struct BitcoinCrypto.PublicKey

/// The hash of a leaf of a taproot script tree: BIP341's `TapLeaf` tagged hash of its leaf version and script.
///
/// Get a leaf's hash with ``TapscriptTree/Leaf/hash``. Tapscript signatures commit to the hash of the leaf they're
/// in, through ``TapscriptExtension``.
public struct TapLeafHash: Hashable, Sendable, CustomStringConvertible {
    /// Creates a leaf hash from its 32 bytes, or returns `nil` for any other number of bytes.
    public init?(_ bytes: some Collection<UInt8>) {
        guard bytes.count == 32 else { return nil }
        self.bytes = Array(bytes)
    }

    package init(unchecked bytes: [UInt8]) {
        self.bytes = bytes
    }

    /// The hash's 32 bytes.
    public let bytes: [UInt8]

    /// The hash's bytes in hexadecimal.
    public var description: String { bytes.hex }
}

/// The hash of a node of a taproot script tree: a leaf's hash, or BIP341's `TapBranch` tagged hash of two nodes.
///
/// The hash of a tree's root is its ``TapscriptTree/merkleRoot``, which a taproot output key commits to. The
/// ``ControlBlock/path`` of a control block is the hashes of the nodes that, with a leaf's hash, prove the leaf is in
/// the tree.
public struct TapNodeHash: Hashable, Sendable, CustomStringConvertible {
    /// Creates a node hash from its 32 bytes, or returns `nil` for any other number of bytes.
    public init?(_ bytes: some Collection<UInt8>) {
        guard bytes.count == 32 else { return nil }
        self.bytes = Array(bytes)
    }

    /// The hash of a leaf, as a node of the tree. In a tree of one leaf, it's the tree's merkle root.
    public init(_ leafHash: TapLeafHash) {
        bytes = leafHash.bytes
    }

    package init(unchecked bytes: [UInt8]) {
        self.bytes = bytes
    }

    /// The hash's 32 bytes.
    public let bytes: [UInt8]

    /// The hash's bytes in hexadecimal.
    public var description: String { bytes.hex }
}

/// The proof that a leaf is in a taproot output's script tree, which spending the leaf puts in the witness after
/// its script (BIP341).
///
/// A control block holds the leaf's version, the parity of the output key, the internal key, and the hashes of the
/// nodes on the leaf's path to the root. Get one with ``TapscriptTree/controlBlock(forLeafAt:internalKey:)``.
public struct ControlBlock: Hashable, Sendable, CustomStringConvertible {
    /// The largest number of nodes in a control block's path: the depth of the deepest script tree.
    static let maxPathCount = 128

    /// Creates a control block from its serialization, or returns `nil` if the bytes aren't one.
    ///
    /// A control block is 33 bytes, for its first byte and internal key, and 32 for each node of its path, to at
    /// most 128 nodes. The internal key is an x-only key, which has to be a point on the curve.
    public init?(_ bytes: some Collection<UInt8>) {
        let bytes = Array(bytes)
        guard bytes.count >= 33, (bytes.count - 33).isMultiple(of: 32), (bytes.count - 33) / 32 <= Self.maxPathCount,
            PublicKey(xOnly: Array(bytes[1..<33])) != nil
        else { return nil }
        serialized = bytes
    }

    package init(unchecked serialized: [UInt8]) {
        self.serialized = serialized
    }

    /// The control block's serialization, as it goes in the witness.
    public let serialized: [UInt8]

    /// The version of the leaf the control block is for: ``TapscriptTree/Leaf/tapscriptVersion`` for tapscript.
    public var leafVersion: Int { Int(serialized[0] & 0xfe) }

    /// Whether the taproot output key has an odd Y coordinate.
    public var hasOddOutputKey: Bool { serialized[0] & 1 == 1 }

    /// The taproot output's internal key, as an x-only key.
    public var internalKey: PublicKey {
        // The initializer checked that the key is valid.
        PublicKey(xOnly: Array(serialized[1..<33]))!
    }

    /// The hashes of the nodes that, with the leaf's hash, compute the tree's merkle root, from the leaf up.
    public var path: [TapNodeHash] {
        stride(from: 33, to: serialized.count, by: 32).map { TapNodeHash(unchecked: Array(serialized[$0..<($0 + 32)])) }
    }

    /// The control block's serialization in hexadecimal.
    public var description: String { serialized.hex }
}
