import Crypto
import Foundation

package import struct BinaryParsing.ParserSpan
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.SHA256d // Internal

/// A Bitcoin transaction.
///
/// A Bitcoin transaction spends a number of coins into new unspent outputs. The newly created coins become potential inputs to subsequent transactions.
///
/// Only in the case of coinbase transactions outputs can be created without spending existing coins. The combined value of such transaction comes from the block's aggregated fees and subsidy.
///
/// A lock time can also be specified for a transaction which prevents it from being processed until a given block or time has passed.
///
/// Version 2 transactions allows for relative lock times based on age of spent outputs.
public struct Transaction: Equatable, Sendable {
    // MARK: - Initializers

    /// Creates a transaction from its inputs and outputs.
    /// - Parameters:
    ///   - version: Defaults fo version 1. Version 2 can be specified to unlock per input relative lock times.
    ///   - locktime: The absolute lock time by which this transaction will be able to be mined. It can be specified as a block height or a calendar date. Disabled by default.
    ///   - ins: The coins this transaction will be spending.
    ///   - outs: The new coins this transaction will create.
    public init(
        version: Version = .v1, locktime: Locktime = .disabled, ins: [Transaction.Input], outs: [TransactionOutput]
    ) {
        self.version = version
        self.locktime = locktime
        self.ins = ins
        self.outs = outs
    }

    // MARK: - Instance Properties

    /// The transaction's version.
    public var version: Version

    /// Lock time value applied to this transaction. It represents the earliest time at which this transaction should be considered valid.
    public var locktime: Locktime

    /// All of the inputs consumed (coins spent) by this transaction.
    public var ins: [Transaction.Input]

    /// The new outputs to be created by this transaction.
    public var outs: [TransactionOutput]

    // MARK: - Computed Properties

    /// The transaction's identifier. More [here](https://learnmeabitcoin.com/technical/txid). Serialized as big-endian.
    public var id: TransactionIdentifier {
        TransactionIdentifier(Hash256(SHA256d.hash(data: data(binaryFormat: .noWitness))))
    }

    package var idHex: String { id.displayHex }

    /// BIP141
    /// The transaction's witness identifier as defined in BIP141. More [here](https://river.com/learn/terms/w/wtxid/). Serialized as big-endian.
    public var witnessID: WitnessTransactionIdentifier {
        guard hasWitness else {
            return WitnessTransactionIdentifier(Hash256(SHA256d.hash(data: data(binaryFormat: .noWitness))))
        }
        if isCoinbase {
            return Self.coinbaseWitnessID
        }
        return WitnessTransactionIdentifier(Hash256(SHA256d.hash(data: data)))
    }

    package var witnessIDHex: String { witnessID.displayHex }

    /// BIP141: Transaction weight is defined as Base transaction size * 3 + Total transaction size (ie. the same method as calculating Block weight from Base size and Total size).
    public var weight: Int { binarySize(format: .noWitness) * 3 + binarySize }

    ///  BIP141: Virtual transaction size is defined as Transaction weight / 4 (rounded up to the next integer).
    public var virtualSize: Int { Int((Double(weight) / 4).rounded(.up)) }

    /// Whether this is a coinbase transaction: one input, spending the ``Outpoint/coinbase`` outpoint.
    public var isCoinbase: Bool {
        ins.count == 1 && ins[0].outpoint == Outpoint.coinbase
    }

    /// The total value of the outputs, in satoshis.
    public var valueOut: Amount {
        outs.reduce(0) { $0 + $1.value }
    }

    /// BIP141
    public var hasWitness: Bool { ins.contains { $0.witness != [] } }

    // MARK: - Instance Methods

    /// Creates an outpoint from a particular output in this transaction to be used when creating an ``Transaction/Input`` instance.
    ///
    /// - Precondition: The transaction has an output at `index`, as for a subscript.
    public func outpoint(_ index: Int) -> Outpoint {
        precondition(outs.indices.contains(index), "Output index out of range")
        return Outpoint(unchecked: id, out: index)
    }

    // MARK: - Type Properties

    // MARK: - Type Methods

    /// A coinbase transaction for a new block, with a BIP141 witness commitment.
    ///
    /// The input script starts with the block height (BIP34). The witness reserved value is zero.
    ///
    /// - Parameters:
    ///   - version: The transaction version, or `nil` for ``Version/current``.
    ///   - blockHeight: The new block's height.
    ///   - out: The output that collects the subsidy and fees.
    ///   - witnessMerkleRoot: The root of the block's witness merkle tree.
    ///   - tag: Text to add to the input script, such as the miner's name.
    public static func coinbase(
        version: Version? = nil, blockHeight: Int, out: TransactionOutput, witnessMerkleRoot: WitnessMerkleRoot,
        tag: String? = nil
    ) -> Self {
        var ops = [Script.Operation.encodeMinimally(blockHeight), .zero]
        if let tag {
            ops.append(.encodeMinimally(Array(tag.utf8)))
        }
        let version = version ?? Transaction.Version.current

        let witnessReservedValue = Hash256.zero
        let coinbaseTx = Transaction(
            version: version,
            ins: [
                .init(outpoint: .coinbase, script: .init(ops), witness: .init([witnessReservedValue.data]))
            ],
            outs: [
                out,
                .init(
                    value: 0,
                    script: Script.witnessCommitment(
                        witnessMerkleRoot: witnessMerkleRoot, witnessReservedValue: witnessReservedValue)),
            ])
        return coinbaseTx
    }

    package static let dummy = Self(ins: [.init(outpoint: .coinbase)], outs: [])
}

extension Transaction {
    // MARK: - Computed Properties

    package static let coinbaseWitnessID = WitnessTransactionIdentifier.zero

    /// BIP141
    private static let segwitMarkerAndFlag: [UInt8] = [0, 1]

    // MARK: - Type Methods

    // No type methods yet.
}

extension Transaction {
    /// Creates a transaction from its serialization, with or without witness data (BIP144).
    ///
    /// - Parameter bytes: The serialized transaction, such as the raw transaction a node relays or a block contains.
    /// - Throws: ``DeserializationError`` unless `bytes` hold one transaction and nothing more.
    public init(_ bytes: some Collection<UInt8>) throws(DeserializationError) {
        try self.init(deserializing: bytes)
    }

    /// The transaction's serialization, with its witness data if it has any (BIP144).
    ///
    /// This is the form a node relays and a block contains, and the one ``witnessID`` hashes.
    public var serialized: [UInt8] { data }

    /// The transaction's serialization, with or without its witness data.
    ///
    /// - Parameter includingWitness: Whether to include witness data, if the transaction has any. Without it, the
    ///   serialization is the legacy form that ``id`` hashes.
    public func serialized(includingWitness: Bool) -> [UInt8] {
        includingWitness ? data : data(binaryFormat: .noWitness)
    }
}

extension Transaction: BinaryCodable {
    package enum BinaryFormat: Equatable, Sendable {
        case noWitness
    }

    //public typealias DecodingError = BinaryDecodingError

    package init(parsing input: inout ParserSpan, format: BinaryFormat?) throws {
        version = try .init(parsing: &input)

        // BIP144 - Check for marker and segwit flag
        let preCheckRange = input.parserRange
        let maybeSegwitMarkerAndFlag = try [UInt8](parsing: &input, byteCount: 2)

        let isSegwit: Bool
        if maybeSegwitMarkerAndFlag == Transaction.segwitMarkerAndFlag {
            isSegwit = true
        } else {
            isSegwit = false
            try input.seek(toRange: preCheckRange)
        }

        if isSegwit && format == .noWitness {
            throw DecodingError.witnessEncoded
        }

        var ins = try [Input](parsing: &input)
        outs = try [TransactionOutput](parsing: &input)

        // BIP144
        if isSegwit {
            for i in ins.indices {
                ins[i].witness = try .init(parsing: &input)
            }
        }
        self.ins = ins

        locktime = try .init(parsing: &input)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: BinaryFormat?) {
        counter.count(version)
        // BIP144
        if format != .noWitness, hasWitness {
            counter.countSize(Transaction.segwitMarkerAndFlag.count)
        }
        counter.count(ins)
        //counter.count(outs)
        outs.countBytes(into: &counter)
        // BIP144
        if format != .noWitness, hasWitness {
            for witness in ins.compactMap({ $0.witness }) {
                counter.count(witness)
            }
        }
        counter.count(locktime)
    }

    package func encode(into out: inout OutputRawSpan, format: BinaryFormat?) throws {
        try version.encode(into: &out)
        // BIP144
        if format != .noWitness, hasWitness {
            out.append(contentsOf: Transaction.segwitMarkerAndFlag)
        }

        try ins.encode(into: &out)
        try outs.encode(into: &out)

        // BIP144
        if format != .noWitness, hasWitness {
            try ins.map(\.witness).encode(into: &out, format: (.unprefixed, nil))
        }
        try locktime.encode(into: &out)
    }
}
