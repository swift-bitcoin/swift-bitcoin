import Atomics
import Metrics
import Tracing

package import class AsyncAlgorithms.AsyncChannel
public import struct BitcoinBase.Amount // Internal
public import struct BitcoinBase.Block
public import struct BitcoinBase.BlockHash
public import struct BitcoinBase.Chainwork
public import struct BitcoinBase.Hash256 // Internal
public import struct BitcoinBase.MerkleRoot // Internal
public import struct BitcoinBase.Outpoint
public import struct BitcoinBase.Script
public import struct BitcoinBase.ScriptConfig // Internal
public import struct BitcoinBase.SignatureHash // Internal
public import struct BitcoinBase.Target // Internal
public import struct BitcoinBase.Transaction
public import struct BitcoinBase.TransactionIdentifier
public import struct BitcoinBase.TransactionOutput // Internal
public import func BitcoinBase.calculateMerkleRoot // Internal
public import func BitcoinBase.calculateWitnessMerkleRoot // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SchnorrSignature // Internal
public import struct BitcoinCrypto.SecretKey
public import struct Foundation.Calendar // Internal
public import struct Foundation.Date
public import class Foundation.FileManager // Internal
public import typealias Foundation.TimeInterval // Internal
public import struct Foundation.URL // Internal
public import func Foundation.floor // Internal
public import struct Logging.Logger

#if Server
    import struct _NIOFileSystem.FilePath
    import struct _NIOFileSystem.FileSystem
#endif

/// A block whose validation status changed, as ``BlockchainService/subscribeToBlocks()`` reports it.
public struct BlockUpdate: Sendable {
    /// The block.
    public let block: Block
    /// The block's new validation status: ``ValidationStatus/merkle`` once its transactions are known,
    /// ``ValidationStatus/active`` once it's connected to the best chain.
    public let status: ValidationStatus
    /// The block's height.
    public let height: Int
}

/// The blockchain service handles blocks and transactions. It will check transactions before being accepted into the ``mempool`` and it will validate blocks before updating the active chain.
///
/// The blockchain is also responsible for detecting and handling chain reorganizations in a way that does not break consensus.
public actor BlockchainService: Sendable {
    private struct Metrics {
        let transactionsCounter = Counter(label: "transactions")
        let headersCounter = Counter(label: "headers")
        let seenBlocksCounter = Counter(label: "blocks_seen")
        let validBlocksCounter = Counter(label: "blocks_valid")
        let validTransactionsCounter = Counter(label: "transactions_valid")
        let blockValidationTimer = Timer(label: "block_validation_time", preferredDisplayUnit: .seconds)
    }

    /// Starts a blockchain, opening its indexes and block files or, for a new data directory or in memory, seeding
    /// the genesis block.
    ///
    /// - Parameters:
    ///   - params: The network's consensus parameters.
    ///   - config: Where to keep the data, and the mempool's policy.
    ///   - logger: The logger for the service's messages.
    /// - Throws: ``BlockchainError/dataDirIssue`` when the data directory can't be created or isn't an absolute path,
    ///   ``BlockchainError/storageFailure`` when an index can't be opened, and ``BlockchainError/blockFileIssue``
    ///   when the block files can't.
    public init(
        params: ConsensusParams = .regtest, config: Config = .init(), logger: Logger = .init(label: "blockchain")
    ) async throws(BlockchainError) {
        self.params = params
        self.config = config
        #if Server
            switch config.dataLocation {
            case .defaultPath:

                // TODO-049: Centralize filesystem setup in service start
                dataDir = FilePath(URL.homeDirectory.relativePath).appending(".swift-bitcoin/data")
            case .custom(path: let customDataDir):
                let customDataDirPath = FilePath(customDataDir)
                guard customDataDirPath.isAbsolute else {
                    logger.error("The data directory must be an absolute path.")
                    throw .dataDirIssue
                }
                dataDir = customDataDirPath
            default:
                dataDir = nil
            }
        #else
            // Persistent storage requires the Server trait (swift-nio, swift-lmdb); it is unavailable on e.g. WebAssembly.
            if case .inMemory = config.dataLocation {
            } else {
                logger.warning("Persistent data locations require the Server trait; using in-memory storage.")
            }
        #endif
        self.logger = logger

        #if Server
            let fm = FileManager.default // TODO-050: Migrate filesystem access to NIOFileSystem
            if let dataDir {
                do {
                    try fm.createDirectory(atPath: dataDir.string, withIntermediateDirectories: true)
                } catch {
                    logger.error("There was an issue accessing/creating the specified data directory.")
                    throw .dataDirIssue
                }
            }
        #endif

        do {
            #if Server
                blockIndex =
                    if let dataDir { try PersistentBlockIndex(path: dataDir, logger: logger) } else {
                        TransientBlockIndex()
                    }
                coinIndex =
                    if let dataDir { try PersistentCoinIndex(path: dataDir, logger: logger) } else {
                        TransientCoinIndex()
                    }
            #else
                blockIndex = TransientBlockIndex()
                coinIndex = TransientCoinIndex()
            #endif
        } catch {
            logger.error("Could not open the indexes: \(error)")
            throw .storageFailure
        }

        #if Server
            let config = BlockStorageConfig(path: dataDir, magic: params.magicBytes, maxBlock: Block.maxSerializedSize)
        #endif
        do {
            #if Server
                blockStorage =
                    if dataDir == nil {
                        try TransientBlockStorage(logger: logger)
                    } else {
                        try await PersistentBlockStorage(config: config, logger: logger)
                    }
            #else
                blockStorage = try TransientBlockStorage(logger: logger)
            #endif
        } catch {
            logger.error("Could not start block storage: \(error)")
            throw .blockFileIssue
        }
        logger.debug("Indexes and storage initialized.")

        logger.debug("Searching for best header and block…")
        if let bestHeader = await blockIndex.bestHeader {
            self.bestHeader = bestHeader
            if bestHeader.status == .active {
                activeTip = bestHeader
            } else {
                logger.debug("Found best header, now searching for best block…")
                activeTip = await blockIndex.bestBlock
                logger.debug("Highest active block: \(activeTip.header.id.displayHex)")
                // The current best block is just the highest active block which may not actually be an ancestor of the best header, so we might need to check for reorgs.
                // Headers fork, could imply a block reorg
                /*
                let bestAncestor = await blockIndex.bestAncestor(of: bestHeader)
                if bestAncestor.header.id != bestBlock.header.id { … }
                */
                startValidation()
            }
        } else {
            logger.debug("No good header, seeding genesis block")
            let genesisBlock = Block.genesis(params)

            let locator: BlockStorageLocator
            do {
                locator = try await blockStorage.storeGenesisBlock(genesisBlock, undo: BlockUndo(spentCoins: []))
            } catch {
                throw .blockFileIssue
            }
            do {
                activeTip = try await blockIndex.addGenesisBlock(genesisBlock, locator: locator)
            } catch {
                throw .storageFailure
            }
            bestHeader = activeTip
        }
        logger.debug("Best block (tip): \(activeTip.header.id.displayHex)")
        logger.debug("Best header: \(bestHeader.header.id.displayHex)")
    }

    /// Blockchain consensus parameters.
    ///
    /// Use predefined values for each network – e.g. test, main, regtest, …
    public let params: ConsensusParams

    /// Blockchain configuration.
    public let config: Config

    /// The logger instance for blockchain events.
    package let logger: Logger

    private lazy var metrics = Metrics()

    /// Path to the data directory where blocks and indices are stored.
    #if Server
        private let dataDir: FilePath?
    #endif

    /// The block index which includes headers as well as additional information.
    ///
    /// The index also tracks validation status as well as some calculated fields like chainwork.
    ///
    /// Typically the block index is implemented over a key-value storage or database but the blockchain can also be configured to use a transient in-memory version for regression testing, etc.
    private var blockIndex: any BlockIndex!

    /// The block disk or transient storage which includes block undo (reversal) data.
    private var blockStorage: any BlockStorage

    /// The heighest block with "full" validation status.
    private var activeTip: BlockRef

    /// The heighest block/header which could have less than "full" validation status – i.e. header or merkle.
    ///
    /// The best header may be a fork of the active chain which might not include the best block.
    private var bestHeader: BlockRef

    private var heldBlocks = [BlockHash: (Block, BlockStorageLocator?)]()

    /// The memory pool of transactions of _mempool_.
    ///
    /// Transactions that have been accepted into the mempool must have passed all standardness checks and consensus validation both at the time they were first acknowledged as well as after each new block or chain reorganization.
    public private(set) var mempool = [Transaction]()

    /// Available coins for spending. Coins are also referred to as Unspent Transaction Outputs or UTXOs. The current UTXO set is also known as the _chainstate_.
    private var coinIndex: any CoinIndex!

    /// The fee and policy virtual size of each mempool transaction.
    private var mempoolEntries = [TransactionIdentifier: MempoolEntry]()

    /// Coins generated by mempool transactions.
    private var mempoolCoins = [Outpoint: UnspentOutput]()

    /// Coins spent by mempool transactions.
    private var mempoolExclude = [Outpoint]()

    /// Subscriptions to new blocks.
    private var blockChannels = [AsyncChannel<BlockUpdate>]()

    /// Subscriptions to new transactions.
    private var txChannels = [AsyncChannel<Transaction>]()

    /// Cache of initial block download status, uses Swift Atomics to copy the behavior of `m_cached_finished_ibd` in Bitcoin Core.
    private var finishedIDB = ManagedAtomic<Bool>(false)

    private var currentlyValidating: BlockHash?

    /// The background validation of the blocks whose transactions are known, and its outcome.
    private var validationTask: Task<Result<Void, BlockchainError>, Never>? = nil

    /// Starts validating, in the background, the blocks whose transactions are known.
    private func startValidation() {
        validationTask = Task {
            do throws(BlockchainError) {
                try await validateBlocks()
                return .success(())
            } catch {
                return .failure(error)
            }
        }
    }

    private var reindexing = false
    private var reindexTask: Task<(), Never>? = nil

    /// The height of the best, fully validated block.
    public var height: Int {
        activeTip.height
    }

    /// The height of the best header – i.e. the header with the most accumulated proof-of-work or _chainwork_.
    ///
    /// Note that this is not a header count as there may be orphaned or stale headers. More over an empty blockchain with just the genesis block would imply a `headerHeight` value of 0.
    public var headerHeight: Int {
        bestHeader.height
    }

    /// The identifier (hash) of the best known block. Also referred to as the tip of the blockchain.
    public var tip: BlockHash {
        activeTip.header.id
    }

    /// Returns a list of known chain tips across all forks.
    ///
    /// The result includes the active tip and any stale or forked tips discovered in the index.
    /// This property performs an asynchronous search and logs timing information.
    public var chainTips: [ChainTipSummary] {
        get async {
            let clock = ContinuousClock()
            let start = clock.now

            let result = await blockIndex.findChainForks().map { ChainTipSummary($0) }

            let time = clock.now - start
            logger.info("\(result.count) tips found in \(time)")

            return result
        }
    }

    /// The network's genesis block, the first block of the chain.
    public var genesisBlock: Block {
        Block.genesis(params)
    }

    /// Whether the blockchain is synchronized with the best header.
    ///
    /// Being synchronized means that the best  known block and the best known header are the same. In other words, the status of the best header is fully validated.
    public var isSynchronized: Bool {
        bestHeader.status == .active
    }

    /// Whether the best header is younger than 24 hours.
    package var hasRecentHeader: Bool {
        bestHeader.header.time > .now.addingTimeInterval(-60 * 60 * 24)
    }

    /// The time of the best block.
    public var time: Date {
        activeTip.header.time
    }

    /// The difficulty of the best block.
    public var difficulty: Double {
        activeTip.difficulty
    }

    /// The median time, calculated using the timestamps of the last 11 blocks starting from the best known block.
    public var medianTime: Date {
        get async {
            await medianTimePast(for: activeTip)
        }
    }

    /// How far along is the blockchain from being fully validated and synchronized.
    public var verificationProgress: Double {
        guessVerificationProgress(activeTip)
    }

    /// Whether the blockchain is in initial block download (IBD) mode.
    ///
    /// IBD status can affect how the node operates and communicates with peers. For instance, it may refrain from validating and relaying transactions until the blockchain is fully synchronized.
    public var isInitialBlockDownload: Bool {
        checkInitialBlockDownload()
    }

    /// Accumulated proof-of-work by the block which has the most.
    public var chainwork: Chainwork {
        activeTip.chainwork
    }

    /// Size of blocks on disk, including undo data.
    ///
    /// This excludes any related block indices or anything outside the blocks data directory.
    public var sizeOnDisk: Int {
        get async {
            await blockStorage.sizeOnDisk
        }
    }

    /// The whole UTXO set, for tests.
    package var unspentOutputs: [Outpoint: UnspentOutput] {
        get async {
            await coinIndex.coins
        }
    }

    /// The unspent output at `outpoint` in the UTXO set of the best chain, or `nil` if it's spent or never existed;
    /// mempool transactions' outputs aren't included.
    ///
    /// - Throws: ``BlockchainError/storageFailure`` when the coin index can't be read.
    public func unspentOutput(for outpoint: Outpoint) async throws(BlockchainError) -> UnspentOutput? {
        try await coin(outpoint)
    }

    /// Use ``shutdown()`` to free blockchain resources asynchronously.
    isolated deinit {
        // Intentionally left empty as we wait `deinit async` to be implemented and released as part of Swift evolution.
    }

    /// Cancels concurrent tasks and removes all subscriptions to block and transaction updates.
    public func shutdown() async {
        // TODO-053: Move teardown into async deinit

        // Cancel reindex task and wait for it to fishish
        reindexTask?.cancel()
        _ = await reindexTask?.value

        // Cancel validation task and wait for it to fishish
        validationTask?.cancel()
        _ = await validationTask?.value

        await blockStorage.flush() // Flush blocks and undo to disk

        // Removes all subscriptions to block and transaction updates.
        for blockChannel in blockChannels {
            unsubscribe(blockChannel)
        }
        for txChannel in txChannels {
            unsubscribe(txChannel)
        }
    }

    private func nextBlockToValidate() async -> BlockRef? {
        if bestHeader.status == .active {
            return nil
        }
        precondition(bestHeader.height > activeTip.height)

        let activeTip = activeTip
        let nextHeight = activeTip.height + 1
        let nextRefs = await blockIndex.getAll(at: nextHeight)
        // Actor re-entry, at this point the active tip could have already changed
        guard activeTip == self.activeTip else {
            return await nextBlockToValidate()
        }
        let nextChildren = nextRefs.filter { $0.header.previous == activeTip.header.id }
        precondition(!nextChildren.isEmpty)
        // TODO-054: Fix validation with multiple connections

        let nextRef: BlockRef
        if nextChildren.count == 1 {
            nextRef = nextChildren[0]
        } else {
            nextRef = await blockIndex.ancestor(of: bestHeader, at: nextHeight)
            precondition(nextRef.header.previous == activeTip.header.id)
        }

        if nextRef.status == .merkle {
            return nextRef
        }
        return nil
    }

    /// Gets a fully validated block by height complete with transactions.
    public func blockID(at height: Int) async -> BlockHash? {
        guard height >= 0, activeTip.height >= height else {
            return nil
        }
        return await blockIndex.get(at: height).header.id
    }

    /// Returns a block header, meaning a block without it's transactions.
    public func header(for id: BlockHash) async -> Block? {
        guard let blockRef = await blockIndex.get(id) else {
            return nil
        }
        return blockRef.header
    }

    /// Gets a fully validated block by height complete with transactions.
    ///
    /// Usually called from unit tests.
    public func block(at height: Int) async -> Block? {
        guard height >= 0, activeTip.height >= height else {
            return nil
        }
        let blockRef = await blockIndex.get(at: height)
        guard let locator = blockRef.locator else {
            return nil
        }
        return if let (block, _) = try? await blockStorage.retrieve(locator) {
            block
        } else { nil }
    }

    /// Gets a fully validated block by ID complete with transactions.
    public func block(for id: BlockHash) async -> Block? {
        guard let blockRef = await blockIndex.get(id), let locator = blockRef.locator,
            activeTip.height >= blockRef.height
        else {
            return nil
        }
        return if let (block, _) = try? await blockStorage.retrieve(locator) {
            block
        } else { nil }
    }

    /// Gets a fully validated block by ID complete with transactions.
    public func height(for id: BlockHash) async -> Int? {
        guard let blockRef = await blockIndex.get(id) else {
            return nil
        }
        return blockRef.height
    }

    /// Summarized information about a block.
    public func blockInfo(for id: BlockHash) async -> BlockInfo? {
        guard let ref = await blockIndex.get(id) else {
            return nil
        }
        // TODO-055: Choose best child by validation state and chainwork
        let refNext =
            if ref.height < activeTip.height {
                await blockIndex.get(at: ref.height + 1)
            } else {
                BlockRef?.none
            }

        let medianTime = await medianTimePast(for: ref)
        return .init(
            next: refNext?.header.id,
            height: ref.height,
            confirmations: activeTip.height - ref.height + 1,
            status: ref.status,
            difficulty: ref.difficulty,
            chainwork: ref.chainwork,
            medianTime: medianTime
        )
    }

    /// Updates about blocks, from now on: each block the blockchain accepts, with its status.
    ///
    /// The stream ends when the caller stops iterating it, or when the blockchain service stops.
    ///
    /// ```swift
    /// for await update in await blockchain.blockUpdates() {
    ///     print(update.height, update.block.id)
    /// }
    /// ```
    public func blockUpdates() -> AsyncStream<BlockUpdate> {
        let channel = subscribeToBlocks()
        return channel.stream { [weak self] in await self?.unsubscribe(channel) }
    }

    /// The transactions the memory pool accepts, from now on.
    ///
    /// The stream ends when the caller stops iterating it, or when the blockchain service stops.
    public func transactionUpdates() -> AsyncStream<Transaction> {
        let channel = subscribeToTransactions()
        return channel.stream { [weak self] in await self?.unsubscribe(channel) }
    }

    /// Subscribes to block updates, with backpressure: each send waits for the subscriber.
    package func subscribeToBlocks() -> AsyncChannel<BlockUpdate> {
        blockChannels.append(.init())
        return blockChannels.last!
    }

    /// Subscribes to memory pool transactions, with backpressure: each send waits for the subscriber.
    package func subscribeToTransactions() -> AsyncChannel<Transaction> {
        txChannels.append(.init())
        return txChannels.last!
    }

    /// Removes a subscription to block updates.
    package func unsubscribe(_ channel: AsyncChannel<BlockUpdate>) {
        channel.finish()
        blockChannels.removeAll(where: { $0 === channel })
    }

    /// Removes a subscription to memory pool transactions.
    package func unsubscribe(_ channel: AsyncChannel<Transaction>) {
        channel.finish()
        txChannels.removeAll(where: { $0 === channel })
    }

    /// Produces a discontinuous list of block hashes in descending height order that may be used to request missing headers from a peer.
    package func blockLocator() async -> [BlockHash] {
        await blockIndex.makeBlockLocator(from: bestHeader)
    }

    /// Finds headers using a discontinuous list of block hashes ordered by descending height.
    package func headers(matching locator: [BlockHash]) async -> [Block] {
        // TODO-056: Traverse via block.previous for reorg robustness
        var hitHeight = Int?.none
        for blockID in locator {
            if let ref = await blockIndex.get(blockID) {
                hitHeight = ref.height
                break
            }
        }
        guard let hitHeight else { return [] }
        let maxHeight = activeTip.height
        var heightTo = maxHeight
        let heightFrom = hitHeight + 1
        guard heightFrom <= heightTo else { return [] }
        if heightTo - heightFrom + 1 > 200 {
            heightTo = heightFrom + 199 // The limit is 200 but we are using a closed range
        }
        var headers = [Block]()
        for height in heightFrom...heightTo {
            let blockRef = await blockIndex.get(at: height)
            headers.append(blockRef.header)
        }
        return headers
    }

    /// Returns the IDs of the headers missing transactions up to a maximum defined by the function argument.
    package func nextMissingBlocks(max numberOfBlocks: Int, exclude: Set<BlockHash> = []) async -> [BlockHash] {
        precondition(numberOfBlocks > 0 && numberOfBlocks <= Self.blockDownloadWindow)
        return await blockIndex.missingBlocks(tip: bestHeader, stop: activeTip, max: numberOfBlocks, exclude: exclude)
    }

    /// Returns multiple fully validated blocks matching the provided IDs.
    package func blocks(matching blockIDs: [BlockHash]) async -> [Block] {
        var ret = [Block]()
        for blockID in blockIDs {
            guard let blockRef = await blockIndex.get(blockID), let locator = blockRef.locator,
                blockRef.status == .active
            else {
                continue
            }
            guard let (block, _) = try? await blockStorage.retrieve(locator) else {
                continue
            }
            ret.append(block)
        }
        return ret
    }

    /// Reverts the last block and its effects on the UTXO set; does nothing while blocks are still being
    /// validated.
    ///
    /// - Throws: ``BlockchainError/blockFileIssue`` or ``BlockchainError/storageFailure`` when the block's undo data
    ///   or the UTXO set can't be read or written.
    public func undoLastBlock() async throws(BlockchainError) {
        guard isSynchronized else {
            return
        }
        try await undoCoins(activeTip)
        activeTip = await blockIndex.undoLastBlock()
        bestHeader = activeTip
    }

    private func undoCoins(_ ref: BlockRef) async throws(BlockchainError) {
        // TODO-057: Let callers supply block and undo data

        guard let locator = ref.locator else {
            preconditionFailure("The chain tip block must have a disk locator")
        }
        let (block, maybeUndo): (Block, BlockUndo?)
        do {
            (block, maybeUndo) = try await blockStorage.retrieve(locator)
        } catch {
            throw .blockFileIssue
        }
        guard let undo = maybeUndo else { throw .blockFileIssue }
        var outpointsToRemove = [Outpoint]()
        var newCoins = [Outpoint: UnspentOutput]()
        var undoIndex = 0
        for tx in block.txs {
            for input in tx.ins {
                if let coin = undo.spentCoins[undoIndex] {
                    newCoins[input.outpoint] = coin
                }
                undoIndex += 1
            }
            for i in tx.outs.indices {
                outpointsToRemove.append(Outpoint(unchecked: tx.id, out: i))
            }
        }
        try await updateCoins(remove: outpointsToRemove, add: newCoins)
    }

    /// Updates the UTXO set, throwing ``BlockchainError/storageFailure`` when the coin index fails.
    @discardableResult
    private func updateCoins(remove: [Outpoint], add: [Outpoint: UnspentOutput]) async throws(BlockchainError)
        -> [UnspentOutput?]
    {
        do {
            return try await coinIndex.update(remove: remove, add: add)
        } catch {
            logger.error("Coin index update failed: \(error)")
            throw .storageFailure
        }
    }

    /// The unspent output at `outpoint` in the UTXO set, for the mempool.
    private func mempoolCoin(_ outpoint: Outpoint) async throws(TransactionValidationError) -> UnspentOutput? {
        do throws(BlockchainError) {
            return try await coin(outpoint)
        } catch {
            throw .storageFailure
        }
    }

    /// The unspent output at `outpoint` in the UTXO set, throwing ``BlockchainError/storageFailure`` when the coin
    /// index fails.
    private func coin(_ outpoint: Outpoint) async throws(BlockchainError) -> UnspentOutput? {
        do {
            return try await coinIndex.get(outpoint)
        } catch {
            logger.error("Coin index read failed: \(error)")
            throw .storageFailure
        }
    }

    private func redoCoins(_ ref: BlockRef) async throws(BlockchainError) {
        // TODO-057: Let callers supply block and undo data

        guard let locator = ref.locator else {
            preconditionFailure("The chain tip block must have a disk locator")
        }
        let block: Block
        do {
            (block, _) = try await blockStorage.retrieve(locator)
        } catch {
            throw .blockFileIssue
        }

        let newBlockHeight = ref.height

        var outpointsToRemove = [Outpoint]()
        for tx in block.txs {
            for input in tx.ins {
                outpointsToRemove.append(input.outpoint)
            }
        }
        var newCoins = [Outpoint: UnspentOutput]()
        for tx in block.txs {
            for (i, out) in tx.outs.enumerated() {
                let outpoint = Outpoint(unchecked: tx.id, out: i)
                if outpointsToRemove.contains(outpoint) {
                    continue // Spend from the same block
                }
                newCoins[outpoint] = .init(out, height: newBlockHeight, isCoinbase: tx.isCoinbase)
            }
        }
        try await updateCoins(remove: outpointsToRemove, add: newCoins)
    }

    /// Starts rebuilding the block index and the UTXO set from the stored blocks, in the background; see
    /// ``reindex(decodeOnly:headersOnly:)``.
    public func startReindex() async {
        guard !reindexing else {
            precondition(reindexTask != nil)
            logger.info("Re-indexation already in progress")
            return
        }
        logger.info("Starting re-indexation…")
        precondition(reindexTask == nil)
        reindexTask = Task {
            do throws(BlockchainError) {
                try await reindex()
            } catch {
                logger.error("Re-indexation failed: \(error)")
            }
        }
    }

    /// Whether a re-indexation is in progress.
    public var isReindexing: Bool {
        reindexing
    }

    /// Cancels the re-indexation in progress, if any; the indexes are left as far as it got.
    public func stopReindex() async {
        guard reindexing else {
            precondition(reindexTask == nil)
            return
        }
        logger.info("Stopping re-indexation…")
        precondition(reindexTask != nil)
        reindexTask?.cancel()
        Task {
            _ = await reindexTask?.value
            precondition(!reindexing)
            reindexTask = nil
        }
    }

    /// Rebuilds the block index and the UTXO set from the stored blocks, validating each block again.
    ///
    /// - Parameters:
    ///   - decodeOnly: Only read and decode the stored blocks, to measure storage speed; the indexes are cleared and
    ///     not rebuilt.
    ///   - headersOnly: Rebuild the block index with headers only, without validating the blocks.
    /// - Throws: ``BlockchainError/storageFailure`` when an index can't be recreated, and an error of
    ///   ``processBlock(_:)`` for a stored block that's invalid.
    public func reindex(decodeOnly: Bool = false, headersOnly: Bool = false) async throws(BlockchainError) {
        logger.info("Re-indexation started\(decodeOnly ? " (decode only)" : "")\(headersOnly ? " (headers only)" : "")")
        reindexing = true
        defer {
            reindexing = false
        }

        // Cancel validation task and wait for it to fishish
        validationTask?.cancel()
        _ = await validationTask?.value

        // Remove directory
        #if Server
            if let path = await coinIndex.path, let dataDir {
                do {
                    coinIndex = try PersistentCoinIndex(path: dataDir, logger: logger)
                    try await FileSystem.shared.removeItem(at: path)
                } catch {
                    logger.error("Issue recreating the coin index: \(error)")
                    throw .storageFailure
                }
            } else {
                coinIndex = TransientCoinIndex()
            }
        #else
            coinIndex = TransientCoinIndex()
        #endif

        // Remove directory
        #if Server
            if let path = await blockIndex.path, let dataDir {
                do {
                    blockIndex = try PersistentBlockIndex(path: dataDir, logger: logger)
                    try await FileSystem.shared.removeItem(at: path)
                } catch {
                    logger.error("Issue recreating the block index: \(error)")
                    throw .storageFailure
                }
            } else {
                blockIndex = TransientBlockIndex()
            }
        #else
            blockIndex = TransientBlockIndex()
        #endif

        await blockStorage.clearUndo()

        let clock = ContinuousClock()
        let start = clock.now

        var maybeIt = await blockStorage.iterator
        guard let genesisBlockIterator = maybeIt else {
            logger.warning("No blocks stored")
            return
        }
        precondition(genesisBlockIterator.block.id == Block.genesis(params).id)
        precondition(genesisBlockIterator.locator == .init(file: 0, offset: 0, undoOffset: 0))
        do {
            activeTip = try await blockIndex.addGenesisBlock(
                genesisBlockIterator.block, locator: genesisBlockIterator.locator)
            bestHeader = activeTip
        } catch {
            logger.error("Could not index genesis block.\n\(error)")
            throw .storageFailure
        }

        logger.info("Block index, coins, undo data cleared")

        var count = 1
        var lastFileTime = start
        var file = genesisBlockIterator.locator.file

        if Task.isCancelled {
            logger.info("Reindexation cancelled")
            return
        }

        maybeIt = await blockStorage.next(genesisBlockIterator, includeUndo: false)
        while let it = maybeIt /* , count < 10000*/ {
            if it.locator.file != file {
                logger.info(
                    "Reindexed file \(file); Blocks: \(count); Time: \(clock.now - lastFileTime); Progress: \(guessVerificationProgress(activeTip))"
                )
                count = 0
                file = it.locator.file
                lastFileTime = clock.now
            }
            count += 1

            if !decodeOnly {
                if headersOnly, let prev = await checkConnectivity(it.block.header, locator: it.locator) {
                    _ = try await processHeader(it.block.header, previousHeader: prev)
                } else if !headersOnly {
                    try await processBlock(it.block, isRequested: true, immediate: true, locator: it.locator)
                }
            }

            if Task.isCancelled {
                logger.info("Reindexation cancelled")
                return
            }

            maybeIt = await blockStorage.next(it, includeUndo: false)
        }

        let time = clock.now - start
        logger.info("Reindex finished in \(time); Blocks: \(activeTip.height + 1); Headers: \(bestHeader.height + 1)")
    }

    /// Searches the mempool for missing transactions from the provided list.
    package func missingTransactions(matching ids: [TransactionIdentifier]) async -> [TransactionIdentifier] {
        var newIDs = ids
        for tx in mempool {
            if ids.contains(tx.id) {
                newIDs.removeAll { $0 == tx.id }
            }
        }
        // TODO-059: Decide whether to inspect confirmed transactions further
        /*
        for locator in await blockIndex.locators {
            guard let (block, _) = try? await blockStorage.retrieve(locator) else {
                continue
            }
            for tx in block.txs {
                if ids.contains(tx.id) {
                    newIDs.removeAll { $0 == tx.id }
                }
            }
        }
        */
        return newIDs
    }

    /// Finds out which of the blocks/headers from the provided list are not yet in the blockchain.
    package func missingBlocks(matching ids: [BlockHash]) async -> [BlockHash] {
        await blockIndex.calculateMissingBlocks(ids)
    }

    /// Gets a transaction by ID looking into mempool and blocks.
    public func transaction(identifiedBy id: TransactionIdentifier) async -> Transaction? {
        for tx in mempool {
            if id == tx.id {
                return tx
            }
        }
        for locator in await blockIndex.storageLocators {
            guard let (block, _) = try? await blockStorage.retrieve(locator) else {
                continue
            }
            for tx in block.txs {
                if id == tx.id {
                    return tx
                }
            }
        }
        return nil
    }

    /// Finds transactions in mempool which match any of the provided IDs.
    package func transactions(matching ids: [TransactionIdentifier]) async -> [Transaction] {
        var ret = [Transaction]()
        for tx in mempool {
            if ids.contains(tx.id) {
                ret.append(tx)
            }
        }
        return ret
    }

    /// Checks mempool for missing transactions.
    package func mempoolTransactions(shortIDs: [UInt64], header: Block, nonce: UInt64) -> [Transaction?] {
        let (first, second) = header.shortTransactionIDParams(nonce: nonce)
        let mempoolShortIDs = mempool.map { tx in tx.shortID(first: first, second: second) }
        return shortIDs.map { id in
            guard let i = mempoolShortIDs.firstIndex(of: id) else {
                return nil
            }
            return mempool[i]
        }
    }

    /// Logic for calculating which blocks to download from a given peer, given our current tip.
    package func findNextBlocksToDownload(
        bestKnownBlock: BlockRef?, lastCommonBlock: BlockRef?, count: Int, exclude: Set<BlockHash>
    ) async -> (blocksToDownload: [BlockHash], updatedLastCommonBlock: BlockRef?) {
        if count == 0 {
            return ([], lastCommonBlock)
        }

        // Make sure pindexBestKnownBlock is up to date, we'll need it.
        //ProcessBlockAvailability(peer.m_id);

        guard let bestKnownBlock = bestKnownBlock else {
            return ([], lastCommonBlock)
        }

        if bestKnownBlock.chainwork < activeTip.chainwork || bestKnownBlock.chainwork < params.minChainwork {
            // This peer has nothing interesting.
            return ([], lastCommonBlock)
        }

        // When syncing with AssumeUtxo and the snapshot has not yet been validated,
        // abort downloading blocks from peers that don't have the snapshot block in their best chain.
        // We can't reorg to this chain due to missing undo data until validation completes,
        // so downloading blocks from it would be futile.
        /*const CBlockIndex* snap_base{m_chainman.CurrentChainstate().SnapshotBase()};
        if (snap_base && m_chainman.CurrentChainstate().m_assumeutxo == Assumeutxo::UNVALIDATED &&
            state->pindexBestKnownBlock->GetAncestor(snap_base->nHeight) != snap_base) {
            LogDebug(BCLog::NET, "Not downloading blocks from peer=%d, which doesn't have the snapshot block in its best chain.\n", peer.m_id);
            return;
        }*/

        // Determine the forking point between the peer's chain and our chain:
        // pindexLastCommonBlock is required to be an ancestor of pindexBestKnownBlock, and will be used as a starting point.
        // It is being set to the fork point between the peer's best known block and the current tip, unless it is already set to an ancestor with more work than the fork point.
        let forkPoint = await blockIndex.lastCommonAncestor(bestKnownBlock, activeTip)
        let lastCommonBlock: BlockRef = lastCommonBlock ?? forkPoint
        var updatedLastCommonBlock = lastCommonBlock
        if forkPoint.chainwork > lastCommonBlock.chainwork {
            updatedLastCommonBlock = forkPoint
        }
        let ancestor = await blockIndex.ancestor(of: bestKnownBlock, at: lastCommonBlock.height)
        if ancestor != lastCommonBlock {
            updatedLastCommonBlock = forkPoint
        }

        if updatedLastCommonBlock.header.id == bestKnownBlock.header.id {
            return ([], updatedLastCommonBlock)
        }

        let walk = updatedLastCommonBlock
        // Never fetch further than the best block we know the peer has, or more than BLOCK_DOWNLOAD_WINDOW + 1 beyond the last
        // linked block we have in common with this peer. The +1 is so we can detect stalling, namely if we would be able to
        // download that next block if the window were 1 larger.
        let windowEnd = updatedLastCommonBlock.height + Self.blockDownloadWindow

        let nextBlocks = await findNextBlocks(
            bestKnownBlock: bestKnownBlock, lastCommonBlock: &updatedLastCommonBlock, walk: walk, count: count,
            windowEnd: windowEnd, exclude: exclude) //, &m_chainman.ActiveChain(), &nodeStaller);
        return (nextBlocks, updatedLastCommonBlock)
    }

    private func findNextBlocks(
        bestKnownBlock: BlockRef, lastCommonBlock: inout BlockRef, walk: BlockRef, count: Int, windowEnd: Int,
        exclude: Set<BlockHash>
    ) async -> [BlockHash] {
        var blocks = [BlockHash]()
        var walk = walk

        var toFetch: [BlockRef?]
        let maxHeight = min(bestKnownBlock.height, windowEnd + 1)
        // let isLimitedPeer = peer.isLimitedPeer
        // var waitingfor = BlockHash?.none
        while walk.height < maxHeight {
            // Read up to 128 (or more, if more blocks than that are needed) successors of pindexWalk (towards
            // pindexBestKnownBlock) into vToFetch. We fetch 128, because CBlockIndex::GetAncestor may be as expensive
            // as iterating over ~100 CBlockIndex* entries anyway.
            let numberToFetch = min(maxHeight - walk.height, max(count - blocks.count, 128))
            toFetch = .init(repeating: nil, count: numberToFetch)
            walk = await blockIndex.ancestor(of: bestKnownBlock, at: walk.height + numberToFetch)
            toFetch[numberToFetch - 1] = walk
            if numberToFetch > 1 {
                for i in (1...numberToFetch - 1).reversed() {
                    toFetch[i - 1] = await blockIndex.get(toFetch[i]!.header.previous)!
                }
            }

            // Get rid of the optional
            let toFetch = toFetch.compactMap(\.self)

            // Iterate over those blocks in toFetch (in forward direction), adding the ones that are not yet downloaded and not in flight to vBlocks. In the meantime, update pindexLastCommonBlock as long as all ancestors are already downloaded, or if it's already part of our chain (and therefore don't need it even if pruned).
            for blockRef in toFetch {
                // if (!pindex->IsValid(BLOCK_VALID_TREE)) { … }
                guard [.header, .active, .merkle].contains(blockRef.status) else {
                    // We consider the chain that this peer is on invalid.
                    return blocks
                }

                /*if (!CanServeWitnesses(peer) && DeploymentActiveAt(*pindex, m_chainman, Consensus::DEPLOYMENT_SEGWIT)) {
                 // We wouldn't download this block or its descendants from this peer.
                 return;
                 }*/

                // TODO-060: Verify block belongs to best header chain
                if blockRef.status == .merkle || blockRef.status == .active {
                    lastCommonBlock = blockRef
                    continue
                }
                /*if (pindex->nStatus & BLOCK_HAVE_DATA || (activeChain && activeChain->Contains(pindex))) {
                    if (activeChain && pindex->HaveNumChainTxs()) {
                        state->pindexLastCommonBlock = pindex;
                    }
                    continue
                }*/

                // Is block in-flight or being processed?
                if exclude.contains(blockRef.header.id) {
                    continue
                }
                /*
                if (IsBlockRequested(pindex->GetBlockHash())) {
                    if (waitingfor == -1) {
                        // This is the first already-in-flight block.
                        waitingfor = mapBlocksInFlight.lower_bound(pindex->GetBlockHash())->second.first;
                    }
                    continue;
                }*/

                // The block is not already downloaded, and not yet in flight.
                if blockRef.height > windowEnd {
                    // We reached the end of the window.
                    if blocks.count == 0 /*&& waitingfor != peer.m_id)*/ {
                        // We aren't able to fetch anything, but we would be if the download window was one larger.
                        // if (nodeStaller) *nodeStaller = waitingfor;
                    }
                    return blocks
                }

                // Don't request blocks that go further than what limited peers can provide
                /* if is_limited_peer && (state->pindexBestKnownBlock->nHeight - pindex->nHeight >= static_cast<int>(NODE_NETWORK_LIMITED_MIN_BLOCKS) - 2 /* two blocks buffer for possible races */)) {
                    continue;
                }*/

                blocks.append(blockRef.header.id)
                if blocks.count == count {
                    return blocks
                }
            }
        }
        return blocks
    }

    /// Median time past. The median of the last 11 blocks.
    ///
    /// BIP113
    private func medianTimePast(for header: BlockRef) async -> Date {
        let blockRefs = await blockIndex.get(from: header, count: 11)
        let median = blockRefs.map(\.header.time).sorted()
        precondition(median.startIndex == 0)
        return median[median.count / 2]
    }

    /// Verification progress of the best block known so far.
    ///
    /// This function could be adapted to return the verification progress for any arbitrary block.
    private func guessVerificationProgress(_ block: BlockRef) -> Double {
        let data = params.chainData

        if block.chainTxCount == 0 {
            logger.debug(
                "Block \(block.header.id.displayHex) has unset m_chain_tx_count. Unable to estimate verification progress."
            )
            return 0
        }

        let now = nowSeconds()

        let blockTime =
            if abs(now - block.header.time.timeIntervalSince1970) <= 2 * 60 * 60 && bestHeader.height >= block.height {
                // When the header is known to be recent, switch to a height-based approach. This ensures the returned value is quantized when close to "1.0", because some users expect it to be. This also  avoids relying too much on the exact miner-set timestamp, which may be off.
                now - Double(bestHeader.height - block.height) * Double(params.powTargetSpacing)
            } else {
                block.header.time.timeIntervalSince1970
            }

        let chainDataTime = TimeInterval(data.time)

        let txTotal =
            if block.chainTxCount <= data.txCount {
                Double(data.txCount) + (now - chainDataTime) * data.txRate
            } else {
                Double(block.chainTxCount) + (now - blockTime) * data.txRate
            }
        return min(Double(block.chainTxCount) / txTotal, 1.0)
    }

    /// Whether we are in Initial Block Download (IBD) mode.
    ///
    /// Note that though this function is non-mutating, we may end up modifying `finishedIDB`, which is a performance-related implementation detail.
    ///
    /// This function is similar to `ChainstateManager::IsInitialBlockDownload()` in Bitcoin Core (`validation.cpp`).
    private func checkInitialBlockDownload() -> Bool {
        // Optimization: pre-test latch before taking the lock.
        if finishedIDB.load(ordering: .relaxed) {
            return false
        }

        // Currently this function is never called before the blockchain service has started which includes the initialization of the block storage. The process could become more async in the future so leaving the below line commented out for now.
        // if await blockStorage.status == .starting { return true }

        if params.minChainwork > activeTip.chainwork {
            return true
        }

        let maxTipAge = TimeInterval(24 * 60 * 60) // 24 hours
        let maxTipTime = Date(timeIntervalSince1970: nowSeconds() - maxTipAge)
        if activeTip.header.time < maxTipTime {
            return true
        }

        logger.info("Leaving InitialBlockDownload (latching to false)")
        finishedIDB.store(true, ordering: .relaxed)
        return false
    }

    /// Size of the "block download window": how far ahead of our current height do we fetch?
    /// Larger windows tolerate larger download speed differences between peer, but increase the potential degree of disordering of blocks on disk (which make reindexing and pruning harder). We'll probably want to make this a per-peer adaptive value at some point.
    package static let blockDownloadWindow = 1024
}

// MARK: - Add transaction (policy)

/// Add transaction.
extension BlockchainService {
    /// Returns the fee and policy virtual size of a mempool transaction.
    ///
    /// - Parameter id: The transaction's identifier.
    /// - Returns: The entry, or `nil` if the transaction isn't in the mempool.
    public func mempoolEntry(for id: TransactionIdentifier) -> MempoolEntry? {
        mempoolEntries[id]
    }

    /// Adds a transaction to the mempool.
    ///
    /// A transaction must pass consensus and standardness checks and pay at least
    /// ``Config/minRelayFeeRate`` for its policy virtual size, or it's rejected with
    /// ``TransactionValidationError/feeTooLow``.
    public func addTransaction(_ tx: Transaction) async throws(TransactionValidationError) {
        metrics.transactionsCounter.increment()

        let requireStandard = true // Overrideable by parameter (for test/regtest networks only) in Bitcoin Core
        let prevouts: [TransactionOutput]
        let entry: MempoolEntry
        do {
            (prevouts, entry) = try await mempoolAcceptPreChecks(tx, requireStandard: requireStandard)
        } catch {
            logger.warning("Mempool precheck failed for tx \(tx.id.displayHex)\n\(error)")
            throw error
        }

        // Check that we have at leat one non-genesis block
        guard activeTip.header.previous != BlockHash.zero else {
            logger.warning("Only genesis block exists")
            return
        }

        do {
            do {
                try tx.verifyScripts(prevouts: prevouts, config: .standard)
            } catch {
                logger.error("Failed script validation: \(error)")
                throw TransactionValidationError.scriptError
            }

            // TODO-062: Pass validation cache into policy checks
            do {
                try tx.verifyScripts(prevouts: prevouts, config: .mandatory)
            } catch {
                logger.error("Failed script validation: \(error)")
                throw TransactionValidationError.scriptError
            }
        } catch {
            logger.error("Failed transaction check\n\n\(error)")
            return
        }

        mempool.append(tx)
        mempoolEntries[tx.id] = entry

        // Notify other nodes of new tx
        Task {
            await withDiscardingTaskGroup {
                for channel in txChannels {
                    $0.addTask {
                        await channel.send(tx)
                    }
                }
            }
        }

        // Remove coins
        mempoolExclude += tx.ins.map(\.outpoint)
        // Add coins
        let txid = tx.id
        for (i, out) in tx.outs.enumerated() {
            mempoolCoins[Outpoint(unchecked: txid, out: i)] = .init(out)
        }
    }

    /// Run the policy checks on a given transaction, excluding any script checks.
    /// Looks up inputs, calculates feerate, considers replacement, evaluates package limits, etc. As this function can be invoked for "free" by a peer, only tests that are fast should be done here (to avoid CPU DoS).
    ///
    /// Analog to Bitcoin Core's `MemPoolAccept::PreChecks()`.
    ///
    /// - Returns: The outputs the transaction spends, and its fee and policy virtual size.
    private func mempoolAcceptPreChecks(_ tx: Transaction, requireStandard: Bool)
        async throws(TransactionValidationError) -> ([TransactionOutput], MempoolEntry)
    {
        do {
            try tx.check()
        } catch {
            logger.warning("Error checking transaction: \(error)")
            throw .transactionCheckError(error)
        }

        // Coinbase is only valid in a block, not as a loose transaction
        guard !tx.isCoinbase else {
            throw .coinbaseTransaction
        }

        // Rather not work on nonstandard transactions (unless -testnet/-regtest)
        if requireStandard {
            // The following are overridable runtime options in Bitcoin Core
            let maxDatacarrierBytes = Script.defaultAcceptDatacarrier ? Script.maxOpReturnRelay : 0
            let permitBareMultisig = Script.defaultPermitBareMultisig
            let dustRelayFeerate = Transaction.dustRelayFee
            do {
                try tx.isStandard(
                    maxDatacarrierBytes: maxDatacarrierBytes, permitBareMultisig: permitBareMultisig,
                    dustRelayFeerate: dustRelayFeerate)
            } catch {
                logger.warning("Non-standard transaction: \(error)")
                throw .nonStandardTransaction(error)
            }
        }

        // Transactions smaller than 65 non-witness bytes are not relayed to mitigate CVE-2017-12842.
        guard tx.binarySize(format: .noWitness) >= Transaction.minStandardNonWitnessSize else {
            throw .smallTransactionSize
        }

        // Only accept nLockTime-using transactions that can be mined in the next
        // block; we don't want our mempool filled up with transactions that can't
        // be mined yet.
        guard await checkFinalTxAtTip(tx, activeChainTip: activeTip) else {
            logger.error("Invalid transaction \(tx.id.displayHex): Premature spend, non-final")
            throw .nonFinalTransaction
        }

        if mempool.map(\.witnessID).contains(tx.witnessID) {
            // Exact transaction already exists in the mempool.
            throw .transactionAlreadyInMempool
        } else if mempool.map(\.id).contains(tx.id) {
            // Transaction with the same non-witness data but different witness (same txid, different wtxid) already exists in the mempool.
            throw .transactionSameNonWitnessDataInMempool
        }

        // do all inputs exist?
        var coins = [UnspentOutput]()
        for txIn in tx.ins {
            // TODO-063: Batch coin index lookups
            guard let coin = try await mempoolCoin(txIn.outpoint) ?? mempoolCoins[txIn.outpoint],
                !mempoolExclude.contains(txIn.outpoint)
            else {
                // Are inputs missing because we already have the tx?
                for out in tx.outs.indices {
                    // Optimistically just do efficient check of cache for outputs
                    guard (try await mempoolCoin(Outpoint(unchecked: tx.id, out: out))) != nil else {
                        throw .transactionAlreadyKnown
                    }
                }
                // Otherwise assume this might be an orphan tx for which we just haven't seen parents yet
                throw .inputsMissingOrSpent
            }
            coins.append(coin)
        }
        let prevouts = coins.map(\.out) // To return

        // Only accept BIP68 sequence locked transactions that can be mined in the next  block; we don't want our mempool filled up with transactions that can't be mined yet.
        // Pass in m_view which has all of the relevant inputs cached. Note that, since m_view's backend was removed, it no longer pulls coins from the mempool.
        let lockPoints: LockPoints
        do throws(BlockchainError) {
            lockPoints = try await calculateLockPointsAtTip(tx, tip: activeTip)
        } catch {
            throw .storageFailure
        }
        do {
            try await checkSequenceLocksAtTip(activeTip, lockPoints: lockPoints)
        } catch {
            logger.error("Invalid transaction \(tx.id.displayHex): Premature spend, BIP68 non-final")
            throw .nonFinalTransaction
        }

        // The mempool holds txs for the next block, so pass height+1 to CheckTxInputs
        let fee: Amount
        do {
            fee = try await tx.checkInputs(
                spendHeight: activeTip.height + 1, coinbaseMaturity: params.coinbaseMaturity, coins: coins)
            // Consensus::CheckTxInputs(tx, state, m_view, m_active_chainstate.m_chain.Height() + 1, ws.m_base_fees))
        } catch {
            throw .transactionCheckError(error)
        }

        if requireStandard {
            do {
                try tx.validateInputsStandardness(prevouts: prevouts)
            } catch {
                logger.warning("\(error)")
                throw .nonStandardPrevouts(error)
            }
        }

        // Check for non-standard witnesses.
        if tx.hasWitness, requireStandard {
            do {
                try tx.isWitnessStandard(prevouts: prevouts)
            } catch {
                logger.warning("\(error)")
                throw .nonStandardWitness(error)
            }
        }

        let sigopsCost = tx.sigopCost(prevouts: prevouts, options: .standard)

        guard sigopsCost <= Transaction.maxStandardSigopsCost else {
            throw .tooManySigops
        }

        let virtualSize = tx.virtualSize(sigopCost: sigopsCost)

        // No individual transactions are allowed below the min relay feerate except from disconnected blocks and
        // transactions in a package (`CheckFeeRate`). Without size limiting, the mempool's dynamic minimum fee rate
        // is never above it.
        guard fee >= config.minRelayFeeRate.fee(forVirtualSize: virtualSize) else {
            logger.warning("Fee too low for tx \(tx.id.displayHex): \(fee) for \(virtualSize) vB")
            throw .feeTooLow
        }

        return (prevouts, MempoolEntry(fee: fee, virtualSize: virtualSize))
    }

    /// This function is equivalent to `CheckFinalTxAtTip()` in Bitcoin Core (`validation.h`) which is itself called by `MemPoolAccept::PreChecks()`
    ///
    /// BIP113
    private func checkFinalTxAtTip(_ tx: Transaction, activeChainTip: BlockRef) async -> Bool {
        // CheckFinalTxAtTip() uses active_chain_tip.Height() + 1 to evaluate nLockTime because when IsFinalTx() is called within AcceptBlock(), the height of the block *being* evaluated is what is used. Thus if we want to know if a transaction can be part of the *next* block, we need to call IsFinalTx() with one more than active_chain_tip.Height().
        let blockHeight = activeChainTip.height + 1

        // BIP113 requires that time-locked transactions have nLockTime set to less than the median time of the previous block they're contained in.
        // When the next block is created its previous block will be the current chain tip, so we use that to calculate the median time passed to IsFinalTx().
        let blockTimeDate = await medianTimePast(for: activeChainTip)
        let blockTime = Int(blockTimeDate.timeIntervalSince1970)

        return tx.isFinal(blockHeight: blockHeight, blockTime: blockTime)
    }

    /// Called from `mempoolAcceptPreChecks()`
    private func calculateLockPointsAtTip(_ tx: Transaction, tip: BlockRef) async throws(BlockchainError)
        -> LockPoints
    {
        var prevHeights = try await calculatePrevHeights(
            tx, tip: tip, excludeCoins: mempoolExclude, auxCoins: mempoolCoins)

        /// TODO-065: Avoid dummy tip lookups in sequence-lock calculation
        let nextTip = BlockRef(
            Block(
                unchecked: Block.versionBitsTopBits, previous: tip.header.id, merkleRoot: .zero,
                time: Date(timeIntervalSince1970: 0), compactTarget: 0, nonce: 0, txs: []),
            height: tip.height + 1, chainwork: .zero, chainTxCount: 0)

        // When SequenceLocks() is called within ConnectBlock(), the height
        // of the block *being* evaluated is what is used.
        // Thus if we want to know if a transaction can be part of the
        // *next* block, we need to use one more than active_chainstate.m_chain.Height()
        let (minHeight, minTime) = await calculateSequenceLocks(
            tx, block: nextTip,
            verifyLocktimeSequence: Transaction.Input.standardLocktimeVerifyOption /* STANDARD_LOCKTIME_VERIFY_FLAGS */,
            previousHeights: &prevHeights)

        // Also store the hash of the block with the highest height of all the blocks which have sequence locked prevouts.
        // This hash needs to still be on the chain for these LockPoint calculations to be valid
        // Note: It is impossible to correctly calculate a maxInputBlock if any of the sequence locked inputs depend on unconfirmed txs, except in the special case where the relative lock time/height is 0, which is equivalent to no sequence lock. Since we assume input height of tip+1 for mempool txs and test the resulting min_height and min_time from CalculateSequenceLocks against tip+1.
        var maxInputHeight = 0
        for height in prevHeights {
            // Can ignore mempool inputs since we'll fail if they had non-zero locks
            if height != nextTip.height {
                maxInputHeight = max(maxInputHeight, height)
            }
        }

        // tip->GetAncestor(max_input_height) should never return a nullptr because max_input_height is always less than the tip height. It would, however, be a bad bug to continue execution, since a LockPoints object with the maxInputBlock member set to nullptr signifies no relative lock time.
        let ancestor = await blockIndex.ancestor(of: tip, at: maxInputHeight)
        return (minHeight, minTime, ancestor)
    }

    /// A helper which calculates heights of inputs of a given transaction.
    ///
    /// Called from `connectBlock()` and `calculateLockPointsAtTip()`.
    ///
    /// - parameter tip The current chain tip. If an input belongs to a mempool
    ///                   transaction, we assume it will be confirmed in the next block.
    /// - parameter tx The transaction being evaluated.
    ///
    /// - returns A vector of input heights or nil, in case of an error.
    private func calculatePrevHeights(
        _ tx: Transaction, tip: BlockRef, excludeCoins: [Outpoint], auxCoins: [Outpoint: UnspentOutput]
    ) async throws(BlockchainError) -> [Int] {
        var prevHeights = [Int]() // tx.ins.count
        for txIn in tx.ins {
            // TODO-063: Batch coin index lookups
            guard let coin = try await coin(txIn.outpoint) ?? auxCoins[txIn.outpoint],
                !excludeCoins.contains(txIn.outpoint)
            else {
                preconditionFailure() // Missing input in transaction
            }
            if coin.isMempool {
                // Assume all mempool transaction confirm in the next block
                prevHeights.append(tip.height + 1)
            } else {
                prevHeights.append(coin.height)
            }
        }
        return prevHeights
    }

    /// Calculates the block height and previous block's median time past at which the transaction will be considered final in the context of BIP 68.
    ///
    /// Also removes from the vector (sets to 0) of input heights any entries which did not correspond to sequence locked inputs as they do not affect the calculation.
    ///
    /// The block reference may be a placeholder reference to a potential new chain tip which will only be used to access ancestors.
    ///
    /// Called from `calculateLockPointsAtTip()` and `sequenceLocks()`.
    ///
    /// BIP68
    private func calculateSequenceLocks(
        _ tx: Transaction, block: BlockRef, verifyLocktimeSequence: Bool, previousHeights: inout [Int]
    ) async -> LockPair {
        precondition(previousHeights.count == tx.ins.count)

        precondition(block.height >= 0 && block.header.time >= Date.distantPast)
        // Warning: `block` may or may not not be a valid reference from our block index. It could also be a placeholder for the next block with only valid height and previous.

        // Will be set to the equivalent height- and time-based nLockTime values that would be necessary to satisfy all relative lock-time constraints given our view of block chain history.
        // The semantics of nLockTime are the last invalid height/time, so use -1 to have the effect of any height or time being valid.
        var minHeight = -1
        var minTime = -1

        // tx.nVersion is signed integer so requires cast to unsigned otherwise we would be doing a signed comparison and half the range of nVersion wouldn't support BIP68.
        let enforceBIP68 = tx.version >= .v2 && verifyLocktimeSequence

        // Do not enforce sequence numbers as a relative lock time unless we have been instructed to
        guard enforceBIP68 else { return (minHeight, minTime) }

        for (inIndex, input) in tx.ins.enumerated() {
            // Sequence numbers with the most significant bit set are not treated as relative lock-times, nor are they given any consensus-enforced meaning at this point.
            if input.sequence.isLocktimeDisabled {
                // The height of this input is not relevant for sequence locks
                previousHeights[inIndex] = 0
                continue
            }

            let coinHeight = previousHeights[inIndex]

            if let locktimeSeconds = input.sequence.locktimeSeconds {
                // NOTE: Subtract 1 to maintain nLockTime semantics
                // BIP68 relative lock times have the semantics of calculating the first block or time at which the transaction would be valid. When calculating the effective block time or height for the entire transaction, we switch to using the semantics of nLockTime which is the last invalid block time or height.  Thus we subtract 1 from the calculated time or height.
                let ancestor = await blockIndex.ancestor(of: block, at: max(coinHeight - 1, 0))
                let coinTimeDate = await medianTimePast(for: ancestor)
                let coinTime = Int(coinTimeDate.timeIntervalSince1970)

                // Time-based relative lock-times are measured from the smallest allowed timestamp of the block containing the txout being spent, which is the median time past of the block prior.
                minTime = max(minTime, coinTime + locktimeSeconds - 1)
            } else if let locktimeBlocks = input.sequence.locktimeBlocks {
                minHeight = max(minHeight, coinHeight + locktimeBlocks - 1)
            } else {
                preconditionFailure() // `input.sequence.isLocktimeDisabled == false`
            }
        }
        return (minHeight, minTime)
    }

    /// BIP68
    ///
    /// Called by  `checkSequenceLocksAtTip()` and `sequenceLocks()`.
    private func evaluateSequenceLocks(_ block: BlockRef, previous: BlockRef, lockPair: LockPair)
        async throws(BlockchainError)
    {
        let blockTimeDate = await medianTimePast(for: previous)
        let blockTime = Int(blockTimeDate.timeIntervalSince1970)
        if lockPair.height >= block.height || lockPair.time >= blockTime {
            logger.error(
                "Non final transaction at block height \(block.height) (future lock time). BIP68 non-final transaction")
            throw .futureLocktime
        }
    }
    /// Checks if the transaction will be final in the next block to be created on top of the new chain.
    ///
    /// This function is equivalent to `CheckSequenceLocksAtTip()` in Bitcoin Core (`validation.h`) which is itself called by `MemPoolAccept::PreChecks()`.
    ///
    ///  Called by `mempoolAcceptPreChecks()`.
    ///
    /// BIP68
    private func checkSequenceLocksAtTip(_ tip: BlockRef, lockPoints: LockPoints) async throws(BlockchainError) {
        // checkSequenceLocksAtTip() uses chainActive.Height()+1 to evaluate height based locks because when SequenceLocks() is called within ConnectBlock(), the height of the block *being* evaluated is what is used.
        // Thus if we want to know if a transaction can be part of the *next* block, we need to use one more than chainActive.Height()

        /// TODO-065: Avoid dummy tip lookups in sequence-lock calculation
        let nextBlockPlaceholder = BlockRef(
            Block(
                unchecked: Block.versionBitsTopBits, previous: tip.header.id, merkleRoot: .zero,
                time: Date(timeIntervalSince1970: 0), compactTarget: 0, nonce: 0, txs: []),
            height: tip.height + 1, chainwork: .zero, chainTxCount: 0)

        try await evaluateSequenceLocks(
            nextBlockPlaceholder, previous: tip, lockPair: (lockPoints.height, lockPoints.time))
    }
}

// MARK: - Add block header (consensus)

/// Add block header (consensus).
extension BlockchainService {
    /// Processes a list of block headers without transactions.
    ///
    /// There may be preexisting headers in the blockchain.
    @discardableResult package func processHeaders(_ headers: [Block]) async throws(BlockchainError)
        -> MultipleHeadersProcessingResult
    {
        var headerRefs = Set<BlockRef>()
        var connectedHeaders = Set<BlockRef>()
        var heldHeaders = Set<BlockHash>()
        for header in headers {
            let result = try await processHeader(header)
            if let processedHeader = result.headerAndPrevious?.header {
                headerRefs.insert(processedHeader)
            }
            connectedHeaders.formUnion(result.connectedHeaders)
            heldHeaders.formUnion(result.heldHeaders)
        }
        return .init(headerRefs: headerRefs, connectedHeaders: connectedHeaders, heldHeaders: heldHeaders)
    }

    /// Processes a list of block headers without transactions.
    ///
    /// There may be preexisting headers in the blockchain.
    package func processHeader(_ header: Block) async throws(BlockchainError) -> SingleHeaderProcessingResult {
        try await processHeader(header, locator: nil)
    }

    /// Processes a block header without its transactions.
    ///
    /// Returns: a reference to the added header plus a list of held headers which ended up being connected.
    private func processHeader(_ header: Block, locator: BlockStorageLocator?) async throws(BlockchainError)
        -> SingleHeaderProcessingResult
    {
        // Header already exist
        if let headerRef = await blockIndex.get(header.id), let prev = await blockIndex.get(header.previous) {
            // Compact block might send us a known header again
            return .init(headerAndPrevious: (headerRef, prev), connectedHeaders: [], heldHeaders: [])
        }

        metrics.headersCounter.increment()

        // Header is not connected to the existing header chain
        guard let prev = await checkConnectivity(header, locator: locator) else {
            return .init(headerAndPrevious: nil, connectedHeaders: [], heldHeaders: [header.id])
        }

        let (headerRef, connectedHeaders) = try await processHeader(header, previousHeader: prev)
        return .init(headerAndPrevious: (headerRef, prev), connectedHeaders: connectedHeaders, heldHeaders: [])
    }

    private func checkConnectivity(_ block: Block, locator: BlockStorageLocator? = nil) async -> BlockRef? {
        guard let previousHeader = await blockIndex.get(block.previous) else {
            heldBlocks[block.id] = (block, locator) // Save header/block for later
            logger.debug(
                "Header \(block.id.displayHex); Previous header not found (holding) \(block.previous.displayHex); Held blocks: \(heldBlocks.count)"
            )
            return nil
        }
        return previousHeader
    }

    /// Validates the block header.
    ///
    /// This function contains similar logic to `ContextualCheckBlockHeader()` in Bitcoin Core's `validation.cpp`.
    private func processHeader(_ header: Block, previousHeader: BlockRef) async throws(BlockchainError) -> (
        BlockRef, Set<BlockRef>
    ) {
        precondition(header.txs.isEmpty)

        try await checkHeader(header, previousHeader: previousHeader)

        let newHeader: BlockRef
        do {
            newHeader = try await blockIndex.addHeader(header)
        } catch {
            // The caller checked that the parent exists.
            throw .orphanHeader
        }

        // Apply reorg

        if newHeader.chainwork > bestHeader.chainwork {
            let previousBest = bestHeader
            bestHeader = newHeader
            if newHeader.header.previous != previousBest.header.id {
                // Headers fork, may imply a block reorg
                let bestAncestor = await blockIndex.bestAncestor(of: bestHeader)
                if bestAncestor.header.id != activeTip.header.id {
                    logger.debug("Reorg detected. Switching the active chain…")
                    // Re-org detected

                    // Cancel current validation task
                    if currentlyValidating != nil {
                        validationTask?.cancel()
                        _ = await validationTask?.value
                        // NOTE: At this point the active chain may have been extended but the "best ancestor" (highest active block in best header ancestry) should not change
                        precondition(currentlyValidating == nil)
                    }

                    // Deactivate current chain
                    let undoneRefs = await blockIndex.undo(from: activeTip, backTo: bestAncestor)
                    for ref in undoneRefs {
                        try await undoCoins(ref)
                    }

                    // Reactivate new chain (if previously active)
                    let reactivatedRefs = await blockIndex.reactivate(from: bestHeader, backTo: bestAncestor)
                    for ref in reactivatedRefs {
                        precondition(ref.status == .active)
                        try await redoCoins(ref)
                    }
                    activeTip = reactivatedRefs.last ?? bestAncestor
                }
            }
        }

        // Look for pending headers to process
        var otherHeaders = Set<BlockRef>()
        for (h, loc) in heldBlocks.values.filter({ $0.0.previous == header.id }) {
            let (ref, otherOtherHeaders) = try await processHeader(h.header, previousHeader: newHeader)
            otherHeaders.insert(ref)
            otherHeaders.formUnion(otherOtherHeaders)
            if !h.txs.isEmpty {
                // TODO-066: Preserve original isRequested flag on held blocks
                try await acceptBlock(h, ref: ref, previous: newHeader, isRequested: false, locator: loc)
            }

            heldBlocks[h.id] = nil
        }
        return (newHeader, otherHeaders)
    }

    private func checkHeader(_ header: Block, previousHeader: BlockRef) async throws(BlockchainError) {
        guard previousHeader.status != .invalid else {
            logger.error("Header \(header.id.displayHex) - part of invalid chain")
            throw .headerPartOfInvalidChain
        }

        // TODO-067: Use strict median-time-past comparison
        guard await header.time >= medianTimePast(for: previousHeader) else {
            logger.error("Header \(header.id.displayHex) - timestamp too old \(header.time)")
            throw .headerTooOld
        }

        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        guard header.time <= calendar.date(byAdding: .hour, value: 2, to: .now)! else {
            logger.error("Header \(header.id.displayHex) - timestamp too new \(header.time)")
            throw .headerTooNew
        }

        let target = await getNextWorkRequired(lastHeader: previousHeader, newBlockTime: header.time, params: params)
        guard header.compactTarget == target else {
            logger.error("Header \(header.id.displayHex) - invalid difficulty target \(header.compactTarget)")
            throw .invalidDifficultyTarget
        }

        guard
            header.id
                .satisfiesProofOfWork(compact: header.compactTarget, powLimit: params.powLimit)
        else {
            //guard try! DifficultyTarget(header.id) <= Difficultyheader.target else {
            logger.error("Header \(header.id.displayHex) - insufficient proof of work \(header.compactTarget)")
            throw .insufficientProofOfWork
        }

        let height = previousHeader.height + 1

        // Testnet4 and regtest only: Check timestamp against prev for difficulty-adjustment blocks to prevent timewarp attacks (see https://github.com/bitcoin/bitcoin/pull/15482).
        if params.preventBlockStorms {
            // Check timestamp for the first block of each difficulty adjustment interval, except the genesis block.
            if height % params.difficultyAdjustmentInterval == 0 {
                guard
                    header.time.timeIntervalSince1970 >= previousHeader.header.time.timeIntervalSince1970
                        - Block.maxTimewarp
                else {
                    logger.error("Header \(header.id.displayHex) - potential timewarp attack")
                    throw .timewarpAttack
                }
            }
        }
        // Reject blocks with outdated version
        if header.version < 2 && height >= params.heightInCoinbaseHeight
            || (header.version < 3 && height >= params.strictDERSignatureHeight)
            || (header.version < 4 && height >= params.cltvHeight)
        {
            logger.error("Header \(header.id.displayHex) - unsupported block version \(header.version)")
            throw .unsupportedBlockVersion
        }
    }

    private func getNextWorkRequired(lastHeader: BlockRef, newBlockTime: Date, params: ConsensusParams) async -> UInt32
    {
        let heightLast = lastHeader.height
        precondition(heightLast >= 0)

        let proofOfWorkLimit = params.powLimit.compactBits

        // Only change once per difficulty adjustment interval
        if (heightLast + 1) % params.difficultyAdjustmentInterval != 0 {
            if params.powAllowMinDifficultyBlocks {
                // Special difficulty rule for testnet:
                // If the new block's timestamp is more than 2 * 10 minutes then allow mining of a min-difficulty block.
                if Int(newBlockTime.timeIntervalSince1970) > Int(lastHeader.header.time.timeIntervalSince1970) + params
                    .powTargetSpacing * 2
                {
                    return proofOfWorkLimit
                } else {
                    // TODO-068: Traverse backwards from last header
                    ///
                    /// ```cpp
                    /// const CBlockIndex* pindex = pindexLast;
                    /// while (pindex->pprev && pindex->nHeight % params.DifficultyAdjustmentInterval() != 0 && pindex->nBits == nProofOfWorkLimit)
                    ///     pindex = pindex->pprev;
                    /// return pindex->nBits;
                    /// ```

                    // Return the last non-special-min-difficulty-rules-block
                    var height = heightLast
                    var header = lastHeader
                    while height > 0 && height % params.difficultyAdjustmentInterval != 0
                        && header.header.compactTarget == proofOfWorkLimit
                    {
                        height -= 1
                        header = await blockIndex.get(at: height)
                    }
                    return header.header.compactTarget
                }
            }
            return lastHeader.header.compactTarget
        }

        // Go back by what we want to be 14 days worth of blocks
        let heightFirst = heightLast - (params.difficultyAdjustmentInterval - 1)
        precondition(heightFirst >= 0)
        let firstHeader = await blockIndex.ancestor(of: lastHeader, at: heightFirst)
        return await calculateNextWorkRequired(
            lastHeader: lastHeader, firstBlockTime: firstHeader.header.time, params: params)
    }

    private func calculateNextWorkRequired(lastHeader: BlockRef, firstBlockTime: Date, params: ConsensusParams) async
        -> UInt32
    {
        if params.powNoRetargeting {
            return lastHeader.header.compactTarget
        }

        let base: BlockRef
        if params.preventBlockStorms {
            // TODO-069: Use ancestor lookup instead of get(at:)
            ///
            /// ```cpp
            /// int nHeightFirst = pindexLast->nHeight - (params.DifficultyAdjustmentInterval()-1);
            /// const CBlockIndex* pindexFirst = pindexLast->GetAncestor(nHeightFirst);
            /// bnNew.SetCompact(pindexFirst->nBits);
            /// ```

            // Here we use the first block of the difficulty period. This way the real difficulty is always preserved in the first block as it is not allowed to use the min-difficulty exception.
            let heightFirst = lastHeader.height - (params.difficultyAdjustmentInterval - 1)
            base = await blockIndex.get(at: heightFirst)
        } else {
            base = lastHeader
        }

        // A header is only accepted with a valid target, so its own nBits always decodes.
        guard let baseTarget = base.header.target else {
            preconditionFailure("accepted header has invalid nBits")
        }

        // Limit adjustment step
        var actualTimespan =
            Int(lastHeader.header.time.timeIntervalSince1970) - Int(firstBlockTime.timeIntervalSince1970)
        if actualTimespan < params.powTargetTimespan / 4 {
            actualTimespan = params.powTargetTimespan / 4
        }
        if actualTimespan > params.powTargetTimespan * 4 {
            actualTimespan = params.powTargetTimespan * 4
        }

        let next = baseTarget.retargeted(
            actualTimespan: actualTimespan,
            targetTimespan: params.powTargetTimespan,
            powLimit: params.powLimit)
        return next?.compactBits ?? 0
    }
}

// MARK: - Add block (consensus)

/// Add block (consensus).
extension BlockchainService {
    /// Checks a block and, when it extends the best chain, validates and connects it, as Bitcoin Core's
    /// `submitblock` does.
    ///
    /// A block on a side chain is stored, and connected if its chain later becomes the best; a chain with more work
    /// replaces the active chain (a reorganization). The block is fully validated before the method returns.
    ///
    /// - Throws: ``BlockchainError`` for an invalid header, a block that fails validation, or a storage failure. A
    ///   block whose transactions fail to connect is marked invalid and validation continues without throwing.
    public func processBlock(_ block: Block) async throws(BlockchainError) {
        try await processBlock(block, isRequested: true, immediate: true)
    }

    /// Processes a block by checking its header and transaction merkle root and then storing it.
    ///
    /// After the merkle root validation the block could be ready for connection to the blockchain. If that's the case, the immediate parameter is used to determine whether the full validation and connection is done on the current `Task` or a new background task.
    @discardableResult package func processBlock(_ block: Block, isRequested: Bool = true, immediate: Bool)
        async throws(BlockchainError) -> SingleHeaderProcessingResult
    {
        let result: Result<SingleHeaderProcessingResult, BlockchainError> = await withSpan(
            "blockchain.processBlock", ofKind: .internal
        ) { span in
            span.attributes["btc.block.hash"] = block.id.displayHex
            span.attributes["btc.tx.count"] = block.txs.count
            do throws(BlockchainError) {
                return .success(
                    try await processBlock(block, isRequested: isRequested, immediate: immediate, locator: nil))
            } catch {
                return .failure(error)
            }
        }
        return try result.get()
    }

    /// The locator parameter is used in calls from the re-indexing process.
    @discardableResult private func processBlock(
        _ block: Block, isRequested: Bool, immediate: Bool = true, locator: BlockStorageLocator?
    ) async throws(BlockchainError) -> SingleHeaderProcessingResult {
        metrics.seenBlocksCounter.increment()

        let headerProcessingResult = try await processHeader(block.header, locator: locator)
        guard let headerAndPrevious = headerProcessingResult.headerAndPrevious else {
            return headerProcessingResult
        }

        let (headerRef, previous) = headerAndPrevious
        switch headerRef.status {
        case .header:
            try await acceptBlock(block, ref: headerRef, previous: previous, isRequested: isRequested, locator: locator)
        case .merkle: break
        case .active, .stale: return headerProcessingResult
        case .invalid: throw .invalidBlockAlreadyExists
        }

        guard currentlyValidating == nil else { return headerProcessingResult }
        startValidation()
        if immediate {
            try await validationTask?.value.get()
        }
        return headerProcessingResult
    }

    /// Processes a block complete with transactions.
    ///
    /// If it is the first time we see this block, its header will be processed first.
    /// If the block builds on the acvite chain tip, it will be connected thus validating its transactions.
    /// Otherwise the index will be updated to reflect that the merkle root has been verified.
    private func acceptBlock(
        _ block: Block, ref blockRef: BlockRef, previous: BlockRef, isRequested: Bool,
        locator: BlockStorageLocator? = nil
    ) async throws(BlockchainError) {
        logger.debug("Processing block \(block.id.displayHex)")

        // Check all requested blocks that we do not already have for validity and save them to disk. Skip processing of unrequested blocks as an anti-DoS measure, unless the blocks have more work than the active chain tip, and aren't too far ahead of it, so are likely to be attached soon.
        guard blockRef.status == .header else {
            logger.warning("Block \(block.id.displayHex) already exists with status \(blockRef.status)")
            // throw .blockAlreadyExists
            return
        }

        if !isRequested { // If we didn't ask for it:
            if block.txs.count != 0 {
                // This is a previously-processed block that was pruned
                logger.warning("Skipping block \(block.id.displayHex): previously-processed block that was pruned")
                // TODO-070: Track transaction count for pruning
                return
            }
            let hasMoreOrSameWork = blockRef.chainwork >= activeTip.chainwork

            // Blocks tha pruning, because pruning will not delete block files that contain any blocks which are too close in height to the tip.  Apply this test regardless of whether pruning is enabled; it should generally be safe to not process unrequested blocks.
            let isTooFarAhead = blockRef.height > activeTip.height + minBlocksToKeep
            if !hasMoreOrSameWork {
                // Don't process less-work chains
                logger.warning("Skipping block \(block.id.displayHex): don't process less-work chains")
                return
            }
            if isTooFarAhead {
                // Block height is too high
                logger.warning("Skipping block \(block.id.displayHex): Block height is too high")
                return
            }

            // Protect against DoS attacks from low-work chains.
            // If our tip is behind, a peer could try to send us low-work blocks on a fake chain that we would never request; don't process these.
            if blockRef.chainwork < params.minChainwork {
                throw .lowWorkChain
            }
        }

        logger.debug("Processing block txs \(block.id.displayHex)")

        let prev = await blockIndex.get(blockRef.header.previous)!
        try await checkBlock(block, previousRef: prev)

        do {
            try await contextualCheckBlock(block, ref: blockRef, previous: previous)
        } catch {
            logger.error("Issue while contextually checking block: \(error)")
            throw .invalidTransactionInBlock(error)
        }

        logger.debug("Block \(block.id.displayHex) merkle status validated")

        // Store block

        let updatedRef: BlockRef
        do {
            let locator =
                if let locator {
                    locator
                } else {
                    try await blockStorage.store(block)
                }
            updatedRef = await blockIndex.updateHeader(blockRef, locator: locator)
            if updatedRef.header.id == bestHeader.header.id {
                bestHeader = updatedRef
            }
        } catch {
            logger.error("Could not save block to disk")
            throw .blockFileIssue
        }
        logger.debug("Block \(block.id.displayHex) saved to disk without undo data")

        // Notify other nodes of new validation status
        Task {
            await withDiscardingTaskGroup {
                for channel in blockChannels {
                    $0.addTask {
                        await channel.send(
                            BlockUpdate(block: block, status: updatedRef.status, height: updatedRef.height))
                    }
                }
            }
        }
    }

    /// Context-independent validity checks.
    ///
    /// Analog to Bitcoin Core's `checkBlock()`. Called from both `acceptBlock()` and `connectBlock()`.
    private func checkBlock(_ block: Block, previousRef: BlockRef) async throws(BlockchainError) {
        // Check that the header is valid (particularly PoW).  This is mostly redundant with the call in AcceptBlockHeader.
        try await checkHeader(block.header, previousHeader: previousRef)

        // Signet only: check block solution
        if let challengeScript = params.signetChallenge /*, checkPOW && */ {
            try checkSignetBlockSolution(block, challenge: challengeScript)
        }

        // Verify merkle root, checking for mutation (CVE-2012-2459): a list with duplicated transactions can
        // have the same merkle root as the honest one. As in Bitcoin Core's CheckBlock (`bad-txns-duplicate`),
        // the body is rejected without marking the header invalid, so the honest block is still accepted later.
        let (expectedMerkleRoot, isMutated) = MerkleRoot.compute(transactionIdentifiers: block.txs.map(\.id))
        guard !isMutated else {
            logger.error("Mutated merkle root")
            throw .mutatedMerkleRoot
        }
        guard block.merkleRoot == expectedMerkleRoot else {
            logger.error("Wrong merkle root")
            throw .wrongMerkleRoot
        }

        // All potential-corruption validation must be done before we do any
        // transaction validation, as otherwise we may mark the header as invalid
        // because we receive the wrong transactions for it.
        // Note that witness malleability is checked in ContextualCheckBlock, so no
        // checks that use witness data may be performed here.

        // Size limits
        guard let firstTx = block.txs.first, block.txs.count * Transaction.witnessScaleFactor <= Block.maxWeight,
            block.binarySize(format: .noWitness) * Transaction.witnessScaleFactor <= Block.maxWeight
        else {
            // size limits failed
            throw .badBlockSize
        }

        // Verify coinbase
        guard firstTx.isCoinbase else {
            // first tx is not coinbase
            logger.error("Missing/mispositioned coinbase transaction")
            throw .missingCoinbaseTransaction
        }
        for tx in block.txs.dropFirst() {
            guard !tx.isCoinbase else {
                // ore than one coinbase
                logger.error("Multiple coinbase transactions")
                throw .multipleCoinbaseTransactions
            }
        }

        // Check transactions
        // Must check for duplicate inputs (see CVE-2018-17144)
        for tx in block.txs {
            do {
                try tx.check()
            } catch {
                // CheckBlock() does context-free validation checks. The only possible failures are consensus failures.
                logger.error("Transaction check failed (tx ID:\(tx.id.displayHex)):\n\(error)")
                throw .failedTransactionCheck(error)
            }
        }

        // This underestimates the number of sigops, because unlike ConnectBlock it does not count witness and p2sh sigops.
        var sigops = 0
        for tx in block.txs {
            sigops += tx.legacySigopCount()
        }
        guard sigops * Transaction.witnessScaleFactor <= Block.maxSigopsCost else {
            // out-of-bounds SigOpCount
            throw .badBlockSigops
        }
    }

    /// Scans the script for a pushdata element starting with the given header.
    /// If found, extracts the bytes after the header as signetSolution, removes them from the script and returns the solution and the cleared script.
    ///
    /// `static bool FetchAndClearCommitmentSection(const std::span<const uint8_t> header, CScript& witness_commitment, std::vector<uint8_t>& result)`
    func findSignetSolution(_ commitment: Script) -> (signetSolution: [UInt8], opIndex: Int)? {
        for (i, op) in commitment.ops.enumerated() {
            if let data = op.pushedData, data.count > signetHeader.count, data.starts(with: signetHeader) {
                let solution = Array(data.dropFirst(signetHeader.count))
                return (solution, i)
            }
        }
        return nil
    }

    /// `std::optional<SignetTxs> SignetTxs::Create(const CBlock& block, const CScript& challenge)`
    package func createSignetTransactions(block: Block, challenge: Script) throws(BlockchainError) -> (
        toSpend: Transaction, spending: Transaction
    ) {
        // find and delete signet signature
        guard let coinbase = block.txs.first else {
            // no coinbase tx in block; invalid
            preconditionFailure("No coinbase transaction in block. Cannot create signet transactions.")
        }

        guard let commitIndex = witnessCommitmentOutputIndex(in: coinbase) else {
            // return std::nullopt; // require a witness commitment
            // preconditionFailure("No witness commitment output in coinbase. Cannot create signet transactions.")
            throw .signetBlockMissingWitnessCommitment
        }
        let witnessCommitment = coinbase.outs[commitIndex].script

        guard let (solution, opIndex) = findSignetSolution(witnessCommitment) else {
            let blockData = block.data(binaryFormat: .signet)
            let toSpend = Transaction(
                version: .v0, locktime: .disabled,
                ins: [
                    .init(outpoint: .coinbase, sequence: .initial, script: [.zero, .pushBytes(blockData)])
                ],
                outs: [
                    .init(value: 0, script: challenge)
                ])
            let spending = Transaction(
                version: .v0, locktime: .disabled,
                ins: [
                    .init(outpoint: toSpend.outpoint(0), sequence: .initial)
                ],
                outs: [
                    .init(value: 0, script: [.return])
                ])
            return (toSpend, spending)
        }

        let script: Script
        do {
            script = try Script(solution, binaryFormat: .prefixed)
        } catch {
            throw .invalidSignetSolutionScript
        }
        let witness: Transaction.Witness
        do {
            witness = try .init(Array(solution.dropFirst(script.binarySize(format: .prefixed))))
        } catch {
            throw .invalidSignetSolutionWitness
        }
        guard solution.count == script.binarySize(format: .prefixed) + witness.binarySize else {
            throw .extraneousSignetSolutionData
        }

        var modifiedBlock = block
        modifiedBlock.txs[0].outs[commitIndex].script.ops[opIndex] = .encodeMinimally(signetHeader)
        modifiedBlock.recalculateMerkleRoot()
        let blockData = modifiedBlock.data(binaryFormat: .signet)

        let toSpend = Transaction(
            version: .v0, locktime: .disabled,
            ins: [
                .init(outpoint: .coinbase, sequence: .initial, script: [.zero, .pushBytes(blockData)])
            ],
            outs: [
                .init(value: 0, script: challenge)
            ])

        let spending = Transaction(
            version: .v0, locktime: .disabled,
            ins: [
                .init(outpoint: toSpend.outpoint(0), sequence: .initial, script: script, witness: witness)
            ],
            outs: [
                .init(value: 0, script: [.return])
            ])

        return (toSpend, spending)
    }

    package func checkSignetBlockSolution(_ block: Block, challenge: Script) throws(BlockchainError) {
        if block.previous == BlockHash.zero {
            return
        }
        // A chain without a challenge script requires no block signatures. Bitcoin Core's signet has no way to
        // configure an empty challenge — `-signetchallenge` falls back to the default one — so this is a
        // Swift Bitcoin extension; without it, an empty challenge is just a script no empty solution satisfies.
        if challenge.ops.isEmpty && challenge.unparsable.isEmpty {
            return
        }
        //static constexpr script_verify_flags BLOCK_SCRIPT_VERIFY_FLAGS = SCRIPT_VERIFY_P2SH | SCRIPT_VERIFY_WITNESS | SCRIPT_VERIFY_DERSIG | SCRIPT_VERIFY_NULLDUMMY;

        let (toSpend, spending) = try createSignetTransactions(block: block, challenge: challenge)

        do {
            try spending.verifyScripts(
                prevouts: [toSpend.outs[0]], config: [.payToScriptHash, .witness, .strictDER, .nullDummy])
        } catch {
            logger.error("signet block signature validation failure: \(error)")
            throw .badSignetBlockSignature
        }
    }

    /// Contextual block checks.
    ///
    /// This function is called when accepting the block but while connecting the block.
    ///
    /// Analog to Bitcoin Core's `ContextualCheckBlock()`.
    private func contextualCheckBlock(_ block: Block, ref: BlockRef, previous: BlockRef)
        async throws(TransactionValidationError)
    {
        // Enforce BIP113 (Median Time Past)
        let enforceLocktimeMedianTimePast = ref.height >= params.csvHeight
        let lockTimeCutoff =
            if enforceLocktimeMedianTimePast {
                Int(await medianTimePast(for: previous).timeIntervalSince1970)
            } else {
                Int(ref.header.time.timeIntervalSince1970)
            }

        for tx in block.txs {
            // Check that all transactions are finalized
            guard tx.isFinal(blockHeight: ref.height, blockTime: lockTimeCutoff) else {
                logger.error("Tx not final: \(tx.id.displayHex)")
                throw .nonFinalTransaction
            }
        }

        // Enforce rule that the coinbase starts with serialized block height
        if ref.height >= params.heightInCoinbaseHeight {
            let expect = Script([.encodeMinimally(ref.height)])
            guard block.txs[0].ins[0].script.data.starts(with: expect.data) else {
                // block height mismatch in coinbase
                throw .badHeightInCoinbase
            }
        }

        // Validation for witness commitments.
        // * We compute the witness hash (which is the hash including witnesses) of all the block's transactions, except the coinbase (where 0x0000....0000 is used instead).
        // * The coinbase scriptWitness is a stack of a single 32-byte vector, containing a witness reserved value (unconstrained).
        // * We build a merkle tree with all those witness hashes as leaves (similar to the hashMerkleRoot in the block header).
        // * There must be at least one output whose scriptPubKey is a single 36-byte push, the first 4 bytes of which are  {0xaa, 0x21, 0xa9, 0xed}, and the following 32 bytes are SHA256^2(witness root, witness reserved value). In case there are multiple, the last one is used.
        try checkWitnessMalleation(block, expectWitnessCommitment: ref.height >= params.segwitHeight)

        // After the coinbase witness reserved value and commitment are verified, we can check if the block weight passes (before we've checked the coinbase witness, it would be possible for the weight to be too large by filling up the coinbase witness, which doesn't change the block hash, so we couldn't mark the block as permanently failed).
        guard block.weight <= Block.maxWeight else {
            // weight limit failed
            throw .badBlockWeight
        }
    }

    /// CheckWitnessMalleation performs checks for block malleation with regard to its witnesses.
    ///
    /// > Note: If the witness commitment is expected (i.e. `expect_witness_commitment = true`), then the block is required to have at least one transaction and the first transaction needs to have at least one input.
    ///
    /// Analog to `CheckWitnessMalleation()` in Bitcoin Core.
    private func checkWitnessMalleation(_ block: Block, expectWitnessCommitment: Bool)
        throws(TransactionValidationError)
    {
        // Block must have at least one transaction and the first transaction must have at least one input.
        guard let coinbase = block.txs.first, !coinbase.ins.isEmpty else {
            preconditionFailure()
        }

        // If the commitment is expected, validate the coinbase witness and commitment.
        if expectWitnessCommitment, let commitIndex = witnessCommitmentOutputIndex(in: coinbase) {
            // Locate the witness commitment output index in the coinbase transaction, if present.
            // BIP141: The witness commitment is an OP_RETURN starting with 0x6a24aa21a9ed || 32-byte commitment.

            // The reserved value must be exactly one 32-byte element in the coinbase's first input witness stack.
            let witnessStack = coinbase.ins[0].witness.stack
            guard witnessStack.count == 1, witnessStack[0].count == 32 else {
                // invalid witness reserved value size
                throw .badWitnessNonceSize
            }
            let reservedBytes = witnessStack[0]
            guard let reservedValue = Hash256(bytes: reservedBytes.span) else {
                throw .badWitnessNonceSize
            }

            // The malleation check is ignored; as the transaction tree itself already does not permit it, it is impossible to trigger in the witness tree.

            // Compute the witness merkle root and compare to the commitment in the OP_RETURN.
            let wmr = calculateWitnessMerkleRoot(block.txs)

            let commitmentScript = coinbase.outs[commitIndex].script
            // OP_RETURN (0x6a) PUSHDATA(36) (0x24) tag(0xaa21a9ed) then 32-byte commitment

            guard /*commitmentScript == */
                commitmentScript.ops.starts(
                    with: Script.witnessCommitment(witnessMerkleRoot: wmr, witnessReservedValue: reservedValue).ops)
            else {
                // witness merkle commitment mismatch
                throw .badWitnessMerkleMatch
            }
            return
        }

        // No witness data is allowed in blocks that don't commit to witness data, as this would otherwise leave room for spam
        for tx in block.txs {
            if tx.hasWitness {
                throw .unexpectedWitness
            }
        }
    }

    // Helper to find the witness commitment output index in a coinbase transaction per BIP141.
    // As in Bitcoin Core's GetWitnessCommitmentIndex, the last commitment found wins: a block may carry
    // several, and everything before the last is ignored.
    private func witnessCommitmentOutputIndex(in coinbase: Transaction) -> Int? {
        var commitmentIndex: Int?
        for (i, out) in coinbase.outs.enumerated() {
            if out.script.isWitnessCommitment {
                commitmentIndex = i
            }
        }
        return commitmentIndex
    }
}

// MARK: - Connect block (consensus)

/// Connect block.
extension BlockchainService {
    private func validateBlocks() async throws(BlockchainError) {
        var maybeNext: BlockRef? = await nextBlockToValidate()
        while let next = maybeNext {
            currentlyValidating = next.header.id
            do {
                try await connectBlock(next)
            } catch {
                switch error {
                case .blockFileIssue, .storageFailure, .headerTooNew:
                    // Disk / storage / clock issue: the block may be fine, so don't poison it.
                    currentlyValidating = nil
                    throw error
                case .mutatedMerkleRoot, .wrongMerkleRoot:
                    // The stored body is unusable but the header is not at fault: reset to header so an honest copy
                    // can be downloaded. A mutated merkle root (CVE-2012-2459) or a merkle mismatch after acceptance
                    // points to a bad stored copy, not a bad header.
                    logger.error(
                        "Unusable block body for \(next.header.id.displayHex), resetting to header for re-download: \(error)"
                    )
                    let reset = await blockIndex.resetToHeader(next)
                    if bestHeader.header.id == reset.header.id {
                        bestHeader = reset
                    }
                default:
                    if Task.isCancelled {
                        // A cancelled validation (shutdown/reorg) may surface as an unrelated error: don't poison the block.
                        currentlyValidating = nil
                        throw error
                    }
                    // A block that fails to connect because it breaks a consensus rule is permanently invalid, as in
                    // Bitcoin Core: mark it so headers building on it are rejected and validation moves on, instead
                    // of failing on the same block over and over with nothing past it ever validating.
                    logger.error(
                        "Failed to connect block \(next.header.id.displayHex), marking it as invalid: \(error)")
                    await blockIndex.markInvalid(next)
                }
            }
            guard !Task.isCancelled else {
                break // Break while-loop otherwise could be stuck trying to connect same block over and over
            }
            maybeNext = await nextBlockToValidate()
        }
        currentlyValidating = nil
    }

    /// If we have a header in our index it updates it's validation. If not it adds the block to the index. Adds the block to storage along with undo information and updates coins (chainstate).
    private func connectBlock(_ blockRef: BlockRef) async throws(BlockchainError) {
        // Can't be genesis block
        precondition(blockRef.header.previous != BlockHash.zero)

        // Always connect to the active chain
        precondition(blockRef.header.previous == activeTip.header.id)

        // Have transactions for block but was never connected
        precondition(blockRef.status == .merkle)

        // Block has no undo data
        guard let blockOnlyLocator = blockRef.locator else {
            preconditionFailure()
        }
        precondition(blockOnlyLocator.undoOffset == -1)

        let block: Block
        do {
            (block, _) = try await blockStorage.retrieve(blockOnlyLocator)
        } catch {
            throw .blockFileIssue
        }

        logger.debug("Connecting block \(block.id.displayHex)")

        let startTime = ContinuousClock.Instant.now

        // Check it again in case a previous version let a bad block in
        // NOTE: We don't currently (re-)invoke ContextualCheckBlock() or ContextualCheckBlockHeader() here. This means that if we add a new  consensus rule that is enforced in one of those two functions, then we  may have let in a block that violates the rule prior to updating the  software, and we would NOT be enforcing the rule here. Fully solving upgrade from one software version to the next after a consensus rule  change is potentially tricky and issue-specific (see NeedsRedownload() for one approach that was used for BIP 141 deployment).
        // Also, currently the rule against blocks more than 2 hours in the future is enforced in ContextualCheckBlockHeader(); we wouldn't want to re-enforce that rule here (at least until we make it impossible for the clock to go backward).
        let prev = await blockIndex.get(blockRef.header.previous)!
        try await checkBlock(block, previousRef: prev)

        let scriptCheckReason: String?
        if let assumeValid = params.assumeValid {
            if let assumeValidRef = await blockIndex.get(assumeValid) {
                if await blockIndex.ancestor(of: assumeValidRef, at: blockRef.height).header.id != blockRef.header.id {
                    scriptCheckReason =
                        blockRef.height > assumeValidRef.height
                        ? "block height above assumevalid height" : "block not in assumevalid chain"
                } else if await blockIndex.ancestor(of: bestHeader, at: blockRef.height).header.id != blockRef.header.id
                {
                    scriptCheckReason = "block not in best header chain"
                } else if params.minChainwork > bestHeader.chainwork {
                    scriptCheckReason = "best header chainwork below minimumchainwork"
                } else if blockProofEquivalentTime(to: bestHeader, from: blockRef, tip: bestHeader) <= 60 * 60 * 24 * 7
                    * 2
                {
                    scriptCheckReason = "block too recent relative to best header"
                } else {
                    scriptCheckReason = nil
                }
            } else {
                scriptCheckReason = "assumevalid hash not in headers"
            }
        } else {
            scriptCheckReason = "assumevalid=0 (always verify)"
        }

        if let scriptCheckReason {
            logger.info("Checking scripts validation due to \(scriptCheckReason)")
        } else {
            logger.info("Skipping script validation due to assume valid configuration")
        }

        // Enforce BIP68 (sequence locks)
        let verifyLocktimeSequence = blockRef.height >= params.csvHeight

        // Get the script flags for this block
        let scriptConfig = flags(forBlock: blockRef)

        var fees = Amount(0)
        var sigopsCost = 0
        var tmpExclude = [Outpoint]()
        var tmpCoins = [Outpoint: UnspentOutput]()
        for (txIndex, tx) in block.txs.enumerated() {
            guard !Task.isCancelled else { return }

            var coins = [UnspentOutput]()
            for txIn in tx.ins {
                guard !tx.isCoinbase else {
                    continue
                }
                guard let coin = try await coin(txIn.outpoint) ?? tmpCoins[txIn.outpoint],
                    !tmpExclude.contains(txIn.outpoint)
                else {
                    logger.warning("Missing UTXO in tx \(tx.id.displayHex)")
                    throw .missingInput
                }
                coins.append(coin)
            }
            let prevouts = coins.map(\.out)

            if !tx.isCoinbase {
                do {
                    fees += try await tx.checkInputs(
                        spendHeight: activeTip.height + 1, coinbaseMaturity: params.coinbaseMaturity, coins: coins)
                } catch {
                    logger.error("Failed transaction check:\n\n\(error)")
                    throw .failedTransactionCheck(error)
                }
                guard fees.isInMoneyRange else {
                    throw .feesOutOfRange
                }

                // Check that transaction is BIP68 final
                // BIP68 lock checks (as opposed to nLockTime checks) must be in ConnectBlock because they require the UTXO set
                var previousHeights = try await calculatePrevHeights(
                    tx, tip: activeTip, excludeCoins: tmpExclude, auxCoins: tmpCoins)
                try await sequenceLocks(
                    tx, block: blockRef, previous: activeTip, verifyLocktimeSequence: verifyLocktimeSequence,
                    previousHeights: &previousHeights)
            }

            // GetTransactionSigOpCost counts 3 types of sigops:
            // * legacy (always)
            // * p2sh (when P2SH enabled in flags and excludes coinbase)
            // * witness (when witness enabled in flags and excludes coinbase)
            sigopsCost += tx.sigopCost(prevouts: prevouts, options: scriptConfig)
            guard sigopsCost <= Block.maxSigopsCost else {
                logger.error(
                    "Block \(block.id.displayHex) exceeds maximum sigops \(sigopsCost) > \(Block.maxSigopsCost)")
                throw .badBlockSigops
            }

            if !tx.isCoinbase, scriptCheckReason != nil {
                do {
                    try tx.verifyScripts(prevouts: prevouts, config: scriptConfig)
                } catch {
                    logger.error("Invalid script in transaction #\(txIndex), block \(block.id.displayHex): \(error)")
                    throw .invalidTransactionInBlock(.scriptError)
                }
            }

            // Remove coins
            tmpExclude += tx.ins.map(\.outpoint)
            // Add coins
            let txid = tx.id
            for (i, out) in tx.outs.enumerated() {
                tmpCoins[Outpoint(unchecked: txid, out: i)] = .init(out, isCoinbase: tx.isCoinbase)
            }
        }

        // Check coinbase
        let coinbaseTx = block.txs[0]
        let blockReward = getBlockSubsidy(blockRef.height) + fees
        // We allow for a portion of the block reward to be left unclaimed.
        guard blockReward >= coinbaseTx.valueOut else {
            logger.error("Coinbase transaction overspends for block \(block.id.displayHex)")
            throw .coinbaseTransactionOverspends
        }

        let unclaimed = blockReward - coinbaseTx.valueOut

        // coinbase "fee" our of range, can this ever happen??
        precondition(unclaimed.isInMoneyRange)

        // Will now update chain tip and coins
        let newBlockHeight = activeTip.height + 1

        var outpointsToRemove = [Outpoint]()
        for tx in block.txs {
            for input in tx.ins {
                outpointsToRemove.append(input.outpoint)
            }
        }
        var newCoins = [Outpoint: UnspentOutput]()
        for tx in block.txs {
            for (i, out) in tx.outs.enumerated() {
                let outpoint = Outpoint(unchecked: tx.id, out: i)
                if outpointsToRemove.contains(outpoint) {
                    continue // Spend from the same block
                }
                newCoins[outpoint] = .init(out, height: newBlockHeight, isCoinbase: tx.isCoinbase)
            }
        }

        // Last chance to exit before modifying coins, mempool, activeTip
        guard !Task.isCancelled else { return }

        let spentCoins = try await updateCoins(remove: outpointsToRemove, add: newCoins)
        let blockUndo = BlockUndo(spentCoins: spentCoins)

        // Clean up mempool and mempoolCoins
        var newMempool = [Transaction]()
        var mpExclude = [Outpoint]()
        var mpCoins = [Outpoint: UnspentOutput]()
        for tx in mempool {
            if try await inputsAvailable(tx, exclude: mpExclude, auxCoins: mpCoins) {
                newMempool.append(tx)
            } else {
                logger.debug("Removing tx from mempool: \(tx.id.displayHex)")
                continue
            }
            // Remove coins
            mpExclude += tx.ins.map(\.outpoint)
            // Add coins
            let txid = tx.id
            for (i, out) in tx.outs.enumerated() {
                mpCoins[Outpoint(unchecked: txid, out: i)] = .init(out)
            }
        }
        mempool = newMempool
        let keptIDs = Set(newMempool.map(\.id))
        mempoolEntries = mempoolEntries.filter { keptIDs.contains($0.key) }
        mempoolExclude = mpExclude
        mempoolCoins = mpCoins

        // Update best block and header
        let newLocator: BlockStorageLocator
        do {
            newLocator = try await blockStorage.store(blockUndo, forBlockAt: blockOnlyLocator)
        } catch {
            throw .blockFileIssue
        }

        activeTip = await blockIndex.updateBlock(
            blockRef, locator: newLocator, status: .active, chainTxCount: activeTip.chainTxCount + block.txs.count)

        if !reindexing {
            logger.info("New tip: \(block.id.displayHex)")
        }

        // Notify other nodes of new tip
        Task { [status = activeTip.status, height = activeTip.height] in
            await withDiscardingTaskGroup {
                for channel in blockChannels {
                    $0.addTask {
                        await channel.send(BlockUpdate(block: block, status: status, height: height))
                    }
                }
            }
        }

        metrics.validBlocksCounter.increment()
        metrics.validTransactionsCounter.increment(by: block.txs.count)
        metrics.blockValidationTimer.record(duration: .now - startTime)

        if bestHeader.header.id == activeTip.header.id {
            bestHeader = activeTip
        }
    }

    private func blockProofEquivalentTime(to: BlockRef, from: BlockRef, tip: BlockRef) -> Int {
        guard let tipTarget = tip.header.target else { return 0 }
        return Chainwork.blockProofEquivalentTime(
            to: to.chainwork, from: from.chainwork, tipTarget: tipTarget, targetSpacing: params.powTargetSpacing)
    }

    /// Called by `BlockchainService.connectBlock()`.
    ///
    /// BIP68
    private func sequenceLocks(
        _ tx: Transaction, block: BlockRef, previous: BlockRef, verifyLocktimeSequence: Bool,
        previousHeights: inout [Int]
    ) async throws(BlockchainError) {
        try await evaluateSequenceLocks(
            block, previous: previous,
            lockPair: await calculateSequenceLocks(
                tx, block: block, verifyLocktimeSequence: verifyLocktimeSequence, previousHeights: &previousHeights))
    }

    package func getBlockSubsidy(_ height: Int) -> Amount {
        let halvings = height / params.subsidyHalvingInterval
        // Force block reward to zero when right shift is undefined.
        if halvings >= 64 {
            return 0
        }

        // Subsidy is cut in half every 210,000 blocks which will occur approximately every 4 years.
        return Amount(rawValue: params.blockSubsidy.rawValue >> halvings)
    }

    /// Checks if a mempool transaction still has all it's inputs available.
    private func inputsAvailable(_ tx: Transaction, exclude: [Outpoint], auxCoins: [Outpoint: UnspentOutput])
        async
        throws(BlockchainError) -> Bool
    {
        precondition(!tx.isCoinbase)
        for input in tx.ins {
            let outpoint = input.outpoint
            // are the actual inputs available?
            guard (try await coin(outpoint) ?? auxCoins[outpoint]) != nil, !exclude.contains(outpoint) else {
                return false
            }
        }
        return true
    }
}

// MARK: - Generate block.

/// Generate.
extension BlockchainService {
    /// Mines `count` blocks on the best chain, each with the mempool's transactions and a coinbase that pays the
    /// subsidy and fees to `script`, as Bitcoin Core's `generatetodescriptor` does on regtest.
    ///
    /// Mining is a loop over nonces on the current task, so it's only practical at regtest difficulty.
    ///
    /// - Parameters:
    ///   - count: The number of blocks.
    ///   - script: The output script the coinbase pays to.
    ///   - signetSecretKey: On signet, the key that signs the block for the network's challenge.
    ///   - maxTries: The most nonces to try for each block.
    ///   - blockTime: The blocks' time; the current time when `nil`.
    /// - Returns: The new blocks' hashes, in order.
    /// - Throws: An error of ``generateBlock(to:signetSecretKey:maxTries:blockTime:)``; blocks mined before the error
    ///   stay in the chain.
    @discardableResult public func generateBlocks(
        _ count: Int, to script: Script, signetSecretKey: SecretKey? = nil, maxTries: Int = Config.defaultMaxTries,
        blockTime: Date? = nil
    ) async throws(BlockchainError) -> [BlockHash] {
        var ids = [BlockHash]()
        for _ in 0..<count {
            let block = try await generateBlock(
                to: script, signetSecretKey: signetSecretKey, maxTries: maxTries, blockTime: blockTime ?? .now)
            ids.append(block.id)
        }
        return ids
    }

    /// Mines a block on the best chain with the mempool's transactions and a coinbase that pays the subsidy and fees
    /// to `script`, then empties the mempool.
    ///
    /// Mining is a loop over nonces on the current task, so it's only practical at regtest difficulty.
    ///
    /// - Parameters:
    ///   - script: The output script the coinbase pays to.
    ///   - signetSecretKey: On signet, the key that signs the block for the network's challenge.
    ///   - maxTries: The most nonces to try.
    ///   - blockTime: The block's time.
    /// - Returns: The new block, now the chain's tip.
    /// - Throws: ``BlockchainError/notSynchronized`` while blocks are still being validated,
    ///   ``BlockchainError/proofOfWorkNotFound`` when no nonce meets the target, and an error of ``processBlock(_:)``.
    @discardableResult public func generateBlock(
        to script: Script, signetSecretKey: SecretKey? = nil, maxTries: Int = Config.defaultMaxTries,
        blockTime: Date = .now
    ) async throws(BlockchainError) -> Block {
        try await generateBlock(
            to: script, signetSecretKey: signetSecretKey, initialNonce: 0, maxTries: maxTries, blockTime: blockTime,
            tag: nil, txVersion: nil)
    }

    /// Mines a block, with knobs for tests: the first nonce, a tag in the coinbase, and the coinbase's version.
    @discardableResult package func generateBlock(
        to script: Script, signetSecretKey: SecretKey? = nil, initialNonce: UInt32,
        maxTries: Int = Config.defaultMaxTries,
        blockTime: Date = .now, tag: String? = nil, txVersion: Transaction.Version? = nil
    ) async throws(BlockchainError) -> Block {
        logger.info("Generating blocks with coinbase reward going to public key hash.")

        guard isSynchronized else {
            // Waiting for pending block transactions for known headers
            throw .notSynchronized
        }
        let witnessMerkleRoot = calculateWitnessMerkleRoot(mempool, addCoinbaseID: true)

        let mempoolTxs = mempool

        // Calculate fees
        var totalFees = Amount(0)
        for tx in mempoolTxs {
            totalFees += try await calculateFees(tx, auxCoins: mempoolCoins)
        }

        let blockReward = params.blockSubsidy + totalFees
        var coinbaseTx = Transaction.coinbase(
            version: txVersion, blockHeight: activeTip.height + 1, out: .init(value: blockReward, script: script),
            witnessMerkleRoot: witnessMerkleRoot, tag: tag)

        let previousBlockHash = activeTip.header.id
        let target = await getNextWorkRequired(lastHeader: activeTip, newBlockTime: blockTime, params: params)
        // The header's nonce field is 32 bits wide, whatever the platform's `Int`.
        var nonce = initialNonce

        // Signet: an empty challenge disables block signatures, so there is nothing to sign.
        if let challenge = params.signetChallenge, !challenge.ops.isEmpty || !challenge.unparsable.isEmpty {
            do throws(BlockchainError) {
                try signCoinbase(
                    &coinbaseTx, signetChallenge: challenge, signetSecretKey: signetSecretKey,
                    previousBlockHash: previousBlockHash, blockTime: blockTime, txs: mempoolTxs)
            } catch {
                logger.error("Error while signing signet coinbase: \(error)")
                throw error
            }
        }

        let txs = [coinbaseTx] + mempoolTxs
        let merkleRoot = calculateMerkleRoot(txs)

        guard let decodedTarget = Target(compact: target) else {
            logger.warning("Difficulty not met")
            throw .invalidDifficultyTarget
        }

        var tries = maxTries
        var block: Block
        repeat {
            guard
                let candidate = Block(
                    previous: previousBlockHash, merkleRoot: merkleRoot, time: blockTime, compactTarget: target,
                    nonce: nonce)
            else {
                logger.error(
                    "Block header out of range: the nonce space is exhausted, or the time or target is invalid")
                throw .proofOfWorkNotFound
            }
            block = candidate
            nonce &+= 1
            tries -= 1
        } while tries > 0 && !block.id.meetsTarget(decodedTarget)

        guard block.id.meetsTarget(decodedTarget) else {
            logger.error("Difficulty target not met")
            throw .proofOfWorkNotFound
        }

        block.txs = txs

        // Process the header and block normally
        try await processBlock(block, isRequested: true, immediate: true)

        // Reset mempool
        mempool = []
        mempoolEntries = [:]
        mempoolExclude = []
        mempoolCoins = [:]

        return block
    }

    /// Signs a signet block by adding the signature to the coinbase as challenge solution.
    ///
    /// BIP325
    private func signCoinbase(
        _ coinbaseTx: inout Transaction, signetChallenge challenge: Script, signetSecretKey: SecretKey? = nil,
        previousBlockHash: BlockHash, blockTime: Date, txs: [Transaction]
    ) throws(BlockchainError) {
        guard let commitIndex = witnessCommitmentOutputIndex(in: coinbaseTx) else {
            // We created the witness coinbase transaction in this function.
            preconditionFailure()
        }

        var coinbaseWithSignetHeader = coinbaseTx
        coinbaseWithSignetHeader.outs[commitIndex].script.ops.append(.encodeMinimally(signetHeader))
        // The block time comes from a header this service built, so it fits the header's field.
        let modifiedBlock = Block(
            unchecked: Block.versionBitsTopBits, previous: previousBlockHash,
            merkleRoot: calculateMerkleRoot([coinbaseWithSignetHeader] + txs), time: blockTime, compactTarget: 0,
            nonce: 0,
            txs: [])
        let blockData = modifiedBlock.data(binaryFormat: .signet)

        let toSpend = Transaction(
            version: .v0, locktime: .disabled,
            ins: [
                .init(outpoint: .coinbase, sequence: .initial, script: [.zero, .pushBytes(blockData)])
            ],
            outs: [
                .init(value: 0, script: challenge)
            ])

        var spending = Transaction(
            version: .v0, locktime: .disabled,
            ins: [
                .init(outpoint: toSpend.outpoint(0), sequence: .initial)
            ],
            outs: [
                .init(value: 0, script: [.return])
            ])

        let witness: Transaction.Witness
        if let signetSecretKey {
            guard let sighash = try? spending.taprootSignatureHash(input: 0, prevouts: [toSpend.outs[0]])
            else { throw .badSignetBlockSignature }
            let sig = signetSecretKey.taprootSecretKey().schnorrSignature(forHash: sighash)
            let sigData = SchnorrSignature.Extended(sig).serialized
            witness = [sigData]
            spending.ins[0].witness = witness
        } else {
            witness = []
        }

        do {
            try spending.verifyScripts(
                prevouts: [toSpend.outs[0]], config: [.payToScriptHash, .witness, .strictDER, .nullDummy])
        } catch {
            logger.error("issue generating block: signet block signature validation failure: \(error)")
            throw .badSignetBlockSignature
        }

        if !witness.stack.isEmpty {
            let signetSolution = signetHeader + Script.empty.data(binaryFormat: .prefixed) + witness.data
            coinbaseTx.outs[commitIndex].script.ops.append(.encodeMinimally(signetSolution))
        }
    }

    private func calculateFees(_ tx: Transaction, auxCoins: [Outpoint: UnspentOutput]) async throws(BlockchainError)
        -> Amount
    {
        // Used by `generateBlock(to:)`
        precondition(!tx.isCoinbase)
        var valueIn = Amount(0)
        for input in tx.ins {
            let outpoint = input.outpoint

            guard let coin = try await coin(outpoint) ?? auxCoins[outpoint] else {
                preconditionFailure()
            }
            valueIn += coin.out.value
        }
        return valueIn - tx.valueOut
    }

    /// The script options for this particular block given it's height and whether it's on an exception list; checked against deployment heights of soft fork features.
    ///
    /// Analog to Core's `script_verify_flags GetBlockScriptFlags(const CBlockIndex& block_index, const ChainstateManager& chainman)`.
    private func flags(forBlock ref: BlockRef) -> ScriptConfig {
        // BIP16 didn't become active until Apr 1 2012 (on mainnet, and retroactively applied to testnet)
        // However, only one historical block violated the P2SH rules (on both mainnet and testnet).
        // Similarly, only one historical block violated the TAPROOT rules on mainnet.
        // For simplicity, always leave P2SH+WITNESS+TAPROOT on except for the two violating blocks.
        var flags =
            if let specialConfig = params.scriptConfigExceptions[ref.header.id] {
                specialConfig
            } else {
                ScriptConfig([.payToScriptHash, .witness, .taproot])
            }

        let height = ref.height

        // Enforce the DERSIG (BIP66) rule
        if height >= params.strictDERSignatureHeight {
            flags.insert(.strictDER)
        }

        // Enforce CHECKLOCKTIMEVERIFY (BIP65)
        if height >= params.cltvHeight {
            flags.insert(.checkLocktimeVerify)
        }

        // Enforce CHECKSEQUENCEVERIFY (BIP112)
        if height >= params.csvHeight {
            flags.insert(.checkSequenceVerify)
        }

        // Enforce BIP147 NULLDUMMY (activated simultaneously with segwit)
        if height >= params.segwitHeight {
            flags.insert(.nullDummy)
        }
        return flags
    }
}

package struct SingleHeaderProcessingResult: Sendable {
    package let headerAndPrevious: (header: BlockRef, previous: BlockRef)?
    package let connectedHeaders: Set<BlockRef>
    package let heldHeaders: Set<BlockHash>
}

package struct MultipleHeadersProcessingResult: Sendable {
    package init(headerRefs: Set<BlockRef>, connectedHeaders: Set<BlockRef>, heldHeaders: Set<BlockHash>) {
        self.headerRefs = headerRefs
        self.connectedHeaders = connectedHeaders
        self.heldHeaders = heldHeaders
    }

    package let headerRefs: Set<BlockRef>
    package let connectedHeaders: Set<BlockRef>
    package let heldHeaders: Set<BlockHash>
}

private func nowSeconds() -> TimeInterval {
    var calendar = Calendar(identifier: .iso8601)
    calendar.timeZone = .gmt
    return floor(calendar.date(bySetting: .nanosecond, value: 0, of: Date.now)!.timeIntervalSince1970)
}

private typealias LockPoints = (height: Int, time: Int, ancestor: BlockRef)
private typealias LockPair = (height: Int, time: Int)

/// Block files containing a block-height within MIN_BLOCKS_TO_KEEP of ActiveChain().Tip() will not be pruned.
private let minBlocksToKeep = 288

/// BIP325 Signet header
private let signetHeader: [UInt8] = [0xec, 0xc7, 0xda, 0xa2]
