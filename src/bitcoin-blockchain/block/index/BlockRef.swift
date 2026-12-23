package import struct BinaryParsing.ParserSpan
public import struct BitcoinBase.Block
public import struct BitcoinBase.BlockHash
public import struct BitcoinBase.Chainwork
public import struct BitcoinBase.Hash256
public import struct BitcoinBase.Target
package import typealias BitcoinCrypto.BinaryCodable
package import enum BitcoinCrypto.BinaryDecodingError
package import struct BitcoinCrypto.BinarySizeCounter

/// A block of transactions.
public struct BlockRef: Equatable, Hashable, Sendable {
    // MARK: - Initializers

    init(
        _ block: Block, height: Int, chainwork: Chainwork, chainTxCount: Int, status: ValidationStatus = .header,
        locator: BlockStorageLocator? = nil
    ) {
        self.header = block.header
        self.height = height
        self.chainwork = chainwork
        self.chainTxCount = chainTxCount
        self.status = status
        self.locator = locator
    }

    // MARK: - Instance Properties

    public let header: Block
    public let height: Int
    public let chainwork: Chainwork
    public internal(set) var chainTxCount: Int
    public internal(set) var status: ValidationStatus
    var locator: BlockStorageLocator?

    var skip: BlockHash? = nil

    // MARK: - Computed Properties

    /// Calculate the difficulty for a given block index.
    var difficulty: Double {
        Target(compact: header.target)?.difficulty ?? 0 // DifficultyTarget.getDifficulty(header.target)
    }

    // MARK: - Instance Methods

    public func hash(into hasher: inout Hasher) {
        hasher.combine(header.id)
    }

    // MARK: - Type Properties

    // MARK: - Type Methods

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.header == rhs.header && lhs.height == rhs.height && lhs.chainwork == rhs.chainwork
            && lhs.chainTxCount == rhs.chainTxCount && lhs.status == rhs.status && lhs.locator == rhs.locator
    }
}

extension BlockRef: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        header = try Block(parsing: &input)
        guard header.txs.isEmpty else {
            throw BinaryDecodingError.invalidData("Block header cannot contain transactions")
        }
        height = try Int(UInt32(parsingLittleEndian: &input)) // TODO-036: Validate UInt32 height conversion on decode
        chainwork = try Chainwork(parsing: &input)
        chainTxCount = try Int(UInt32(parsingLittleEndian: &input))
        let statusRaw = try UInt8(parsing: &input)
        guard let status = ValidationStatus(rawValue: statusRaw) else {
            throw BinaryDecodingError.invalidEnumCase
        }
        self.status = status
        let locator: BlockStorageLocator = try .init(parsing: &input)
        self.locator = locator == .placeholder ? nil : locator
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(header)
        counter.count(UInt32.self)
        counter.countSize(Hash256.byteCount)
        counter.count(UInt32.self)
        counter.count(status)
        counter.count(BlockStorageLocator.placeholder)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        try header.encode(into: &out)
        out.append(UInt32(height), as: UInt32.self, .littleEndian)
        chainwork.encode(into: &out)
        out.append(UInt32(chainTxCount), as: UInt32.self, .littleEndian)
        out.append(status.rawValue)
        if let locator {
            try locator.encode(into: &out)
        } else {
            try BlockStorageLocator.placeholder.encode(into: &out)
        }
    }
}

public enum ValidationStatus: UInt8, CustomStringConvertible, Equatable, Hashable, Sendable {
    case header, merkle, active, invalid, stale

    var score: Int {
        switch self {
        case .header: 0
        case .merkle: 1
        case .active: 3
        case .invalid: -1
        case .stale: 2
        }
    }

    public var description: String {
        switch self {
        case .header: "header"
        case .merkle: "merkle"
        case .active: "active"
        case .invalid: "invalid"
        case .stale: "stale"
        }
    }
}

extension ValidationStatus: BinaryCodable {
    package init(parsing input: inout ParserSpan, format: Never?) throws {
        guard let maybeSelf = Self(rawValue: try .init(parsing: &input)) else {
            throw BinaryDecodingError.invalidEnumCase
        }
        self = maybeSelf
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt8.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(rawValue)
    }
}
