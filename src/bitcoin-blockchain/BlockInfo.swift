public import struct BitcoinBase.BlockHash
public import struct BitcoinBase.Chainwork
public import struct Foundation.Date

/// What the blockchain knows about a block: its place in the chain and how far it's validated.
public struct BlockInfo: Sendable {
    package init(
        next: BlockHash?, height: Int, confirmations: Int, status: ValidationStatus, difficulty: Double,
        chainwork: Chainwork, medianTime: Date
    ) {
        self.next = next
        self.height = height
        self.confirmations = confirmations
        self.status = status
        self.difficulty = difficulty
        self.chainwork = chainwork
        self.medianTime = medianTime
    }

    /// The next block in the best chain, or `nil` if the block is the tip or isn't in the best chain.
    public let next: BlockHash?

    /// The block's height.
    public let height: Int

    /// The number of blocks in the best chain from this one to the tip, inclusive: 1 for the tip, 0 for blocks that
    /// aren't in the best chain.
    public let confirmations: Int

    /// How far the block has been validated.
    public let status: ValidationStatus

    /// The block's difficulty, relative to the easiest possible target.
    public let difficulty: Double

    /// The total work of the chain up to and including the block.
    public let chainwork: Chainwork

    /// The median time of the block and its 10 ancestors (BIP113).
    public let medianTime: Date
}
