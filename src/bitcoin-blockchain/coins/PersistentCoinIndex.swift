// Persistent storage depends on swift-nio and swift-lmdb, which the Server trait gates: it is unavailable
// on platforms such as WebAssembly/WASI, where the chain runs in-memory only.
#if Server
    import BitcoinCrypto

    import struct BinaryParsing.ParserSpan
    public import struct BitcoinBase.Outpoint
    package import struct LMDB.Cursor
    package import struct LMDB.Database
    package import struct LMDB.Environment
    package import typealias LMDB.LMDBCodable
    package import struct LMDB.LMDBDecodingError
    import struct Logging.Logger
    package import struct _NIOFileSystem.FilePath
    #if canImport(Android)
        import Android
    #else
        import func Foundation.getpagesize
    #endif

    /// An index plus in-memory storage for coins.
    actor PersistentCoinIndex: CoinIndex {
        init(path: FilePath, logger: Logger) throws {
            self.path = path.appending("coins")
            self.logger = logger

            let env = try initCoinIndexEnv(path: self.path)
            let byID = try env.openDatabase(named: "by-id")

            var coins = [Outpoint: UnspentOutput]()
            try env.read { txn in
                let cursor = try Cursor(txn, database: byID)

                var maybeKv = try cursor.first()
                while let kv = maybeKv {
                    let outpoint = try kv.key(as: Outpoint.self)
                    let coin = try kv.value(as: UnspentOutput.self)
                    coins[outpoint] = coin
                    maybeKv = try cursor.next()
                }
            }
            self.env = env
            self.byID = byID
            self.coins = coins
            logger.info("Loaded coin index: \(coins.count) unspent outputs.")
        }

        let path: FilePath
        private let logger: Logger
        private let env: Environment
        private let byID: Database
        private(set) var coins: [Outpoint: UnspentOutput]

        func get(_ outpoint: Outpoint) -> UnspentOutput? {
            coins[outpoint]
        }

        func update(remove outpointsToRemove: [Outpoint], add coinsToAdd: [Outpoint: UnspentOutput]) throws(CoinsError)
            -> [UnspentOutput?]
        {
            var removedOutpoints = [Outpoint]()
            var removedCoins = [UnspentOutput?]()
            for outpoint in outpointsToRemove {
                guard let coin = coins[outpoint] else {
                    removedCoins.append(nil)
                    continue // Some coins may be spends from within the block
                }
                removedOutpoints.append(outpoint)
                removedCoins.append(coin)
                coins[outpoint] = nil
            }
            // Provably unspendable outputs are never added to the index, analog to Bitcoin Core's `CCoinsViewCache::AddCoin()`.
            let spendableCoins = coinsToAdd.filter { !$0.value.isUnspendable }
            for (outpoint, coin) in spendableCoins {
                coins[outpoint] = coin
            }
            try! updatePersistent(remove: removedOutpoints, add: spendableCoins)
            return removedCoins
        }

        private func updatePersistent(remove outpointsToRemove: [Outpoint], add coinsToAdd: [Outpoint: UnspentOutput])
            throws /*(CoinsError)*/
        {
            do {
                try env.write { txn /*throws(CoinsError)*/ in
                    for outpoint in outpointsToRemove {
                        let deleted: Bool
                        do {
                            deleted = try txn.delete(forKey: outpoint, in: byID)
                            // deleted = try byID.delete(outpoint.data)
                        } catch {
                            logger.error(
                                "Could not delete coin at outpoint \(outpoint.txID.displayHex):\(outpoint.out): \(error)."
                            )
                            throw CoinsError.databaseError(error)
                        }
                        if !deleted {
                            logger.warning(
                                "Attempted to spend a coin missing from the index: \(outpoint.txID.displayHex):\(outpoint.out)."
                            )
                            throw CoinsError.spentCoinNotFound
                        }
                    }
                    for (outpoint, coin) in coinsToAdd {
                        do {
                            try txn.put(coin, forKey: outpoint, in: byID)
                            // try byID.put(coin.data, key: outpoint.data)
                        } catch {
                            logger.error(
                                "Could not store coin at outpoint \(outpoint.txID.displayHex):\(outpoint.out): \(error)."
                            )
                            throw CoinsError.databaseError(error)
                        }
                    }
                }
            } catch {
                //            switch error {
                //            case let .handlerIssue(nestedError):
                //                throw nestedError
                //            default:
                logger.error("Coin index write transaction failed: \(error).")
                throw CoinsError.databaseError(error)
                //            }
            }
        }
    }

    package func initCoinIndexEnv(path: FilePath) throws -> Environment {
        try Environment(
            path: path.string,
            options: .noSubdirectory,
            maxDatabases: 1,
            mapSize: 400_000 * Int(getpagesize()) // , fileMode: 0x755 // S_IRWXU | S_IRGRP | S_IXGRP | S_IROTH | S_IXOTH
        )
    }

    extension Outpoint: LMDBCodable {
        package init(lmdbBytes bytes: RawSpan) throws(LMDBDecodingError) {
            var input = ParserSpan.init(bytes)
            do {
                try self.init(parsing: &input)
            } catch {
                throw .init(Outpoint.self, byteCount: bytes.byteCount, reason: "Malformed")
            }
        }

        package var encodedByteCount: Int {
            binarySize
        }

        package func encode(into out: inout OutputRawSpan) {
            try! self.encode(into: &out, format: nil)
        }
    }

    extension UnspentOutput: LMDBCodable {
        package init(lmdbBytes bytes: RawSpan) throws(LMDBDecodingError) {
            var input = ParserSpan.init(bytes)
            do {
                try self.init(parsing: &input)
            } catch {
                throw .init(UnspentOutput.self, byteCount: bytes.byteCount, reason: "Malformed")
            }
        }

        package var encodedByteCount: Int {
            binarySize
        }

        package func encode(into out: inout OutputRawSpan) {
            try! self.encode(into: &out, format: nil)
        }
    }

#endif // Server
