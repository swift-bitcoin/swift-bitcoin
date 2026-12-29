public import struct BitcoinBase.Transaction

/// Why the blockchain service couldn't start, or couldn't accept or generate a block.
public enum BlockchainError: Error, Equatable, Sendable {
    // MARK: Storage

    /// The data directory couldn't be created or read.
    case dataDirIssue
    /// The block files couldn't be opened, read or written.
    case blockFileIssue
    /// The block or coin index database failed to open, read or write; the service may be in an inconsistent state
    /// and should be restarted.
    case storageFailure

    // MARK: Headers

    /// The header's block version is no longer accepted (BIP34, BIP66, BIP65).
    case unsupportedBlockVersion
    /// The header's previous block isn't known.
    case orphanHeader
    /// The header's compact target isn't the one the difficulty adjustment requires.
    case invalidDifficultyTarget
    /// The header's hash is above its target.
    case insufficientProofOfWork
    /// The header's time isn't after the median time of the previous 11 blocks.
    case headerTooOld
    /// The header's time is more than two hours in the future.
    case headerTooNew
    /// The header builds on a block known to be invalid.
    case headerPartOfInvalidChain
    /// The block's chain has less work than ``ConsensusParams/minChainwork``, so the block wasn't requested.
    case lowWorkChain
    /// The header's time breaks the BIP94 timewarp rule on a difficulty adjustment block.
    case timewarpAttack

    // MARK: Blocks

    /// A block with the same hash is already known to be invalid.
    case invalidBlockAlreadyExists
    /// The block's first transaction isn't a coinbase.
    case missingCoinbaseTransaction
    /// The block has more than one coinbase transaction.
    case multipleCoinbaseTransactions
    /// The coinbase pays more than the block subsidy and fees.
    case coinbaseTransactionOverspends
    /// The block's merkle root doesn't match its transactions.
    case wrongMerkleRoot
    /// The block's transaction list is mutated (CVE-2012-2459): duplicates paired in the merkle tree produce
    /// the same root as the honest list. The header is not at fault, so it stays valid and another — honest —
    /// copy of the block may still be accepted.
    case mutatedMerkleRoot
    /// The block has no transactions, or it weighs more than ``BitcoinBase/Block/maxWeight`` without witnesses.
    case badBlockSize
    /// The block's signature operation cost is over the limit.
    case badBlockSigops
    /// The block spends an output that isn't in the UTXO set.
    case missingInput
    /// The block's transactions' fees are out of the valid amount range.
    case feesOutOfRange
    /// The block has a transaction that isn't final at its height and time.
    case futureLocktime
    /// One of the block's transactions fails its context-free checks.
    case failedTransactionCheck(Transaction.ValidationError)
    /// One of the block's transactions fails validation against the chain.
    case invalidTransactionInBlock(TransactionValidationError)

    // MARK: Signet

    /// The signet block solution doesn't satisfy the challenge.
    case badSignetBlockSignature
    /// The signet solution's script can't be parsed.
    case invalidSignetSolutionScript
    /// The signet solution's witness can't be parsed.
    case invalidSignetSolutionWitness
    /// The signet solution has data after its script and witness.
    case extraneousSignetSolutionData
    /// The signet block's coinbase has no witness commitment, where the solution goes.
    case signetBlockMissingWitnessCommitment

    // MARK: Generation

    /// Blocks can only be generated once every known header's block has been validated.
    case notSynchronized
    /// No nonce under the maximum number of tries gave a hash below the target.
    case proofOfWorkNotFound
}
