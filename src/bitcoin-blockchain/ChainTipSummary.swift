public import struct BitcoinBase.BlockHash

/// The tip of a chain in the block index: the best chain, or a fork of it.
public struct ChainTipSummary: Equatable, Sendable {
    package init(tip: BlockHash, height: Int, branchLength: Int, status: ValidationStatus) {
        self.tip = tip
        self.height = height
        self.branchLength = branchLength
        self.status = status
    }

    init(_ fork: ChainFork) {
        tip = fork.tip.header.id
        height = fork.tip.height
        branchLength = height - fork.start.height + 1
        status = fork.tip.status
    }

    /// The tip's block hash.
    public let tip: BlockHash

    /// The tip's height.
    public let height: Int

    /// The number of blocks from the fork point to the tip; for the best chain, its height plus 1.
    public let branchLength: Int

    /// The tip's validation status: ``ValidationStatus/active`` for the best chain.
    public let status: ValidationStatus
}
