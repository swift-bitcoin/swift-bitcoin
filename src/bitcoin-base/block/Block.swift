import Crypto

package import struct BinaryParsing.ParserSpan
public import typealias BitcoinCrypto.BinaryCodable
public import enum BitcoinCrypto.BinaryDecodingError
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.SHA256d
public import struct Foundation.Date

/// A block of transactions. It may be interpreted as a just a block header when body of transactions is empty. It may also include additional contextual information such as the block's height within the blockchain.
public struct Block: Equatable, Sendable {
    // MARK: - Initializers

    /// Creates a block from its header fields and transactions.
    ///
    /// The header's time has a precision of one second, so `time` is rounded down to the second.
    ///
    /// - Returns: `nil` unless each header field fits its encoding: `version` in `Int32`'s range, `time` from 1970
    ///   to `UInt32.max` seconds later, and `compactTarget` and `nonce` in `0...UInt32.max`.
    public init?(
        version: Int = Self.versionBitsTopBits, previous: BlockHash, merkleRoot: MerkleRoot, time: Date = .now,
        compactTarget: Int, nonce: Int = 0, txs: [Transaction] = []
    ) {
        guard let compactTarget32 = UInt32(exactly: compactTarget), let nonce32 = UInt32(exactly: nonce) else {
            return nil
        }
        self.init(
            version: version, previous: previous, merkleRoot: merkleRoot, time: time,
            compactTarget: compactTarget32, nonce: nonce32, txs: txs)
    }

    /// Creates a block from its header fields and transactions.
    ///
    /// The header's time has a precision of one second, so `time` is rounded down to the second.
    ///
    /// - Returns: `nil` unless each header field fits its encoding: `version` in `Int32`'s range and `time` from
    ///   1970 to `UInt32.max` seconds later.
    public init?(
        version: Int = Self.versionBitsTopBits, previous: BlockHash, merkleRoot: MerkleRoot, time: Date = .now,
        compactTarget: UInt32, nonce: UInt32 = 0, txs: [Transaction] = []
    ) {
        let seconds = time.timeIntervalSince1970.rounded(.down)
        guard (Int(Int32.min)...Int(Int32.max)).contains(version), seconds >= 0, seconds <= Double(UInt32.max)
        else { return nil }
        self.init(
            unchecked: version, previous: previous, merkleRoot: merkleRoot, time: Date(timeIntervalSince1970: seconds),
            compactTarget: compactTarget, nonce: nonce, txs: txs)
    }

    package init(
        unchecked version: Int, previous: BlockHash, merkleRoot: MerkleRoot, time: Date, compactTarget: UInt32,
        nonce: UInt32, txs: [Transaction]
    ) {
        self.version = version
        self.previous = previous
        self.merkleRoot = merkleRoot
        self.time = time
        self.compactTarget = compactTarget
        self.nonce = nonce
        self.txs = txs
    }

    // MARK: - Instance Properties

    /// The block version, which signals soft fork readiness through BIP9 version bits.
    public private(set) var version: Int
    /// The hash of the previous block in the chain.
    public var previous: BlockHash
    /// The root of the merkle tree of the block's transactions.
    ///
    /// Call ``recalculateMerkleRoot()`` after changing ``txs``.
    public var merkleRoot: MerkleRoot
    /// The time the miner put in the header, to the second.
    public private(set) var time: Date

    /// The proof-of-work target in its compact header encoding, Bitcoin Core's `nBits`.
    ///
    /// It's kept as is, because the block hash covers these exact bits, and a block whose bits don't encode a valid
    /// target still has to decode to be rejected. Use ``target`` for the target itself.
    ///
    /// Stored in 32 bits whatever the platform's `Int`, as real blocks' bits are beyond 32-bit `Int`'s range.
    public private(set) var compactTarget: UInt32

    /// The number miners vary to find a block hash that meets the target.
    ///
    /// Stored in 32 bits whatever the platform's `Int`, as real blocks' nonces are beyond 32-bit `Int`'s range.
    public private(set) var nonce: UInt32

    /// The block's transactions, starting with the coinbase. Empty for a header alone.
    public var txs: [Transaction]

    // MARK: - Computed Properties

    /// The block's identifier: the double SHA-256 of its 80-byte header.
    public var id: BlockHash {
        BlockHash(Hash256(SHA256d.hash(data: data(binaryFormat: .headerOnly))))
    }

    /// The proof-of-work target that ``compactTarget`` encodes, or `nil` if it doesn't encode a valid one: negative,
    /// zero or over 256 bits.
    public var target: Target? { Target(compact: compactTarget) }

    /// Returns a copy of self without the transactions – i.e. header only.
    public var header: Self {
        var header = self
        header.txs = []
        return header
    }

    /// The block's weight (BIP141): its size without witness data times 3, plus its full size.
    public var weight: Int {
        binarySize(format: .noWitness) * 3 + binarySize
    }

    // MARK: - Instance Methods

    /// Repopulates the Merkle root in ``merkleRoot`` based on current transactions in ``txs``.
    public mutating func recalculateMerkleRoot() {
        merkleRoot = calculateMerkleRoot(txs)
    }

    // MARK: - Type Properties

    /// BIP9 version bits prefix `0b001…`
    public static let versionBitsTopBits = 0x2000_0000
}

extension Block {
    /// Minimum size of data in bytes.
    package static let minSize = headerSize + 1

    /// Size of header data in bytes.
    package static let headerSize = 80
}

extension Block {
    /// Creates a block from its serialization: the header followed by the transactions, with or without their
    /// witness data.
    ///
    /// - Throws: ``DeserializationError`` unless `bytes` hold one block and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The block's serialization: its header followed by its transactions, with their witness data.
    public var serialized: [UInt8] { data }

    /// The block's serialization, with or without its transactions' witness data.
    ///
    /// - Parameter includingWitness: Whether to include the transactions' witness data. Without it, the
    ///   serialization is the one BIP141 counts as the block's base size.
    public func serialized(includingWitness: Bool) -> [UInt8] {
        includingWitness ? data : data(binaryFormat: .noWitness)
    }
}

extension Block: BinaryCodable {
    package enum BinaryFormat: Equatable, Sendable {
        case headerOnly
        case noWitness

        /// For signet challenge verification. Use only with encoder, not decoder.
        ///
        /// BIP325
        case signet

        /// For block and undo file storage.
        case file(magicBytes: UInt32)
    }

    package init(parsing input: inout ParserSpan, format: BinaryFormat?) throws {
        switch format {
        case nil, .headerOnly, .noWitness:
            let version = Int(try Int32(parsingLittleEndian: &input))
            let previous = try BlockHash(parsing: &input)
            let merkleRoot = try MerkleRoot(parsing: &input)
            let time = Date(timeIntervalSince1970: Double(try UInt32(parsingLittleEndian: &input)))
            let compactTarget = try UInt32(parsingLittleEndian: &input)
            let nonce = try UInt32(parsingLittleEndian: &input)

            let txs: [Transaction] =
                if format == .headerOnly {
                    []
                } else {
                    try [Transaction](parsing: &input, format: format == .noWitness ? (nil, .noWitness) : nil)
                }
            self.init(
                unchecked: version, previous: previous, merkleRoot: merkleRoot, time: time,
                compactTarget: compactTarget,
                nonce: nonce, txs: txs)
        case .signet: throw BinaryDecodingError.invalidData("The signet format is for encoding only")
        case .file(let magicBytes):
            let magic = try UInt32(parsingLittleEndian: &input)
            guard magic == magicBytes else {
                throw BinaryDecodingError.invalidMessageStart
            }
            let length = Int(try UInt32(parsingLittleEndian: &input))
            var trimmedInput = try input.sliceSpan(byteCount: length)
            try self.init(parsing: &trimmedInput)
            try input.seek(toAbsoluteOffset: trimmedInput.endPosition)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: BinaryFormat?) throws {
        switch format {
        case nil, .headerOnly, .noWitness:
            out.append(Int32(version), as: Int32.self, .littleEndian)
            //out.append(contentsOf: previous)
            previous.encode(into: &out)
            //out.append(contentsOf: merkleRoot)
            merkleRoot.encode(into: &out)
            out.append(UInt32(time.timeIntervalSince1970), as: UInt32.self, .littleEndian)
            out.append(compactTarget, as: UInt32.self, .littleEndian)
            out.append(nonce, as: UInt32.self, .littleEndian)
            if format != .headerOnly {
                try txs.encode(into: &out, format: format == .noWitness ? (nil, .noWitness) : nil)
            }
        case .signet:
            out.append(Int32(version), as: Int32.self, .littleEndian)
            //out.append(contentsOf: previous)
            previous.encode(into: &out)
            //out.append(contentsOf: merkleRoot)
            merkleRoot.encode(into: &out)
            out.append(UInt32(time.timeIntervalSince1970), as: UInt32.self, .littleEndian)
        case .file(let magicBytes):
            out.append(magicBytes, as: UInt32.self, .littleEndian)
            out.append(UInt32(binarySize), as: UInt32.self, .littleEndian)
            try encode(into: &out)
        }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: BinaryFormat?) {
        switch format {
        case nil, .headerOnly, .noWitness:
            counter.count(Int32.self)
            counter.countSize(Hash256.byteCount)
            counter.countSize(Hash256.byteCount)
            counter.count(UInt32.self)
            counter.count(UInt32.self)
            counter.count(UInt32.self)
            if format != .headerOnly {
                counter.count(txs, format: format == .noWitness ? (nil, .noWitness) : nil)
            }
        case .signet:
            counter.count(Int32.self)
            counter.countSize(Hash256.byteCount)
            counter.countSize(Hash256.byteCount)
            counter.count(UInt32.self)
        case .file(_):
            counter.count(UInt32.self)
            counter.count(UInt32.self)
            countBytes(into: &counter)
        }
    }
}
