#if Server // Exercises persistent storage (_NIOFileSystem), gated by the Server trait: unavailable on WebAssembly.
    import BitcoinBase
    import BitcoinBlockchain
    import BitcoinCrypto
    import BitcoinWallet
    import Foundation
    import Testing

    import struct _NIOFileSystem.FilePath

    struct BlockchainIntegrationTests {
        /// Checks that some of the newly learned block's transaction might already be in our mempool.
        @Test("New block transaction already in mempool")
        func blockTxInMempool() async throws {
            let aliceKey = SecretKey()
            let alicePK = aliceKey.publicKey
            let bobKey = SecretKey()
            let bobPK = bobKey.publicKey
            let carolKey = SecretKey()
            let carolPK = carolKey.publicKey
            let derekKey = SecretKey()
            let derekPK = derekKey.publicKey
            let errolKey = SecretKey()
            let errolPK = errolKey.publicKey
            let fionaKey = SecretKey()
            let fionaPK = fionaKey.publicKey
            let gabrielKey = SecretKey()
            let gabrielPK = gabrielKey.publicKey

            let alice = try await BlockchainService()
            let bob = try await BlockchainService()

            let genesisBlock = await alice.genesisBlock
            #expect(await bob.genesisBlock == genesisBlock)

            // Mine 100 blocks so block 1's coinbase output reaches maturity.
            var newBlocks = [Block]()
            for _ in 1...100 {
                let newBlock = try await alice.generateBlock(to: .payToPubkeyHash(alicePK))
                newBlocks.append(newBlock)
            }
            #expect(await alice.headerHeight == 100)

            for i in 0..<100 {
                try await bob.processBlock(newBlocks[i])
            }
            #expect(await bob.headerHeight == 100)

            // Grab block 1's coinbase transaction and output.
            let coinbaseTx = newBlocks[0].txs[0]

            var t_a3 = Transaction(
                ins: [.init(outpoint: coinbaseTx.outpoint(0))],
                outs: [
                    .init(value: 1000, script: .payToPubkeyHash(bobPK)),
                    .init(value: 1500, script: .payToPubkeyHash(carolPK)),
                    .init(value: 2000, script: .payToPubkeyHash(derekPK)),
                ])

            var signer = TransactionSigner(tx: t_a3, prevouts: [coinbaseTx.outs[0]])
            try signer.sign(input: 0, with: aliceKey)
            t_a3 = signer.tx

            #expect(await alice.mempool.count == 0)
            try await alice.addTransaction(t_a3)
            #expect(await alice.mempool.count == 1)

            #expect(await bob.mempool.count == 0)
            try await bob.addTransaction(t_a3)
            #expect(await bob.mempool.count == 1)

            let aliceLastBlock = try await alice.generateBlock(to: .payToPubkeyHash(alicePK))
            #expect(await alice.mempool.count == 0)

            #expect(await bob.headerHeight == 100)
            try await bob.processBlock(aliceLastBlock)
            #expect(await bob.headerHeight == 101)
            #expect(await bob.mempool.count == 0)

            var tA1_b2 = Transaction(
                ins: [.init(outpoint: t_a3.outpoint(1))],
                outs: [
                    .init(value: 900, script: .payToPubkeyHash(derekPK)),
                    .init(value: 500, script: .payToPubkeyHash(errolPK)),
                ])
            signer = TransactionSigner(tx: tA1_b2, prevouts: [t_a3.outs[1]])
            try signer.sign(input: 0, with: carolKey)
            tA1_b2 = signer.tx

            var tA0_A2_c2 = Transaction(
                ins: [
                    .init(outpoint: t_a3.outpoint(0)),
                    .init(outpoint: t_a3.outpoint(2)),
                ],
                outs: [
                    .init(value: 1500, script: .payToPubkeyHash(fionaPK)),
                    .init(value: 1400, script: .payToPubkeyHash(gabrielPK)),
                ])
            signer = TransactionSigner(tx: tA0_A2_c2, prevouts: [t_a3.outs[0], t_a3.outs[2]])
            try signer.sign(input: 0, with: bobKey)
            try signer.sign(input: 1, with: derekKey)
            tA0_A2_c2 = signer.tx

            try await bob.addTransaction(tA1_b2)
            #expect(await bob.mempool.count == 1)

            try await bob.addTransaction(tA0_A2_c2)
            #expect(await bob.mempool.count == 2)

            try await alice.addTransaction(tA0_A2_c2)
            #expect(await alice.mempool.count == 1)

            let bobLastBlock = try await bob.generateBlock(to: .payToPubkeyHash(bobPK))
            #expect(await bob.mempool.isEmpty)
            #expect(bobLastBlock.txs[2] == tA0_A2_c2)
            #expect(await bob.headerHeight == 102)

            try await alice.processBlock(bobLastBlock)
            #expect(await alice.mempool.isEmpty)
        }

        @Test func blockUndo() async throws {
            let blockchain = try await BlockchainService(params: .swiftTesting)

            let aliceKey = SecretKey()
            let alicePK = aliceKey.publicKey

            let block = try await blockchain.generateBlock(to: .payToPubkeyHash(alicePK))
            let coinbaseTx1 = block.txs[0]

            let utxoSet1 = await blockchain.unspentOutputs

            let expectedUTXOSet1 = [
                coinbaseTx1.outpoint(0): UnspentOutput(coinbaseTx1.outs[0], height: 1, isCoinbase: true)
            ]

            #expect(utxoSet1 == expectedUTXOSet1)

            let outs1 = [
                TransactionOutput(value: 100_000_000, script: .payToPubkeyHash(alicePK)),
                .init(value: 200_000_000, script: .payToPubkeyHash(alicePK)),
                .init(value: 300_000_000, script: .payToPubkeyHash(alicePK)),
                .init(value: 400_000_000, script: .payToPubkeyHash(alicePK)),
                .init(value: 500_000_000, script: .payToPubkeyHash(alicePK)),
                .init(value: 3_499_999_900, script: .payToPubkeyHash(alicePK)),
            ]
            var tx1 = Transaction(
                ins: [.init(outpoint: coinbaseTx1.outpoint(0))],
                outs: outs1)

            var signer = TransactionSigner(tx: tx1, prevouts: [coinbaseTx1.outs[0]])
            try signer.sign(input: 0, with: aliceKey)
            tx1 = signer.tx

            try await blockchain.addTransaction(tx1)
            #expect(await blockchain.mempool.count == 1)

            var tx2 = Transaction(
                ins: [.init(outpoint: tx1.outpoint(5))],
                outs: [
                    TransactionOutput(value: 600_000_000, script: .payToPubkeyHash(alicePK)),
                    .init(value: 700_000_000, script: .payToPubkeyHash(alicePK)),
                    .init(value: 800_000_000, script: .payToPubkeyHash(alicePK)),
                    .init(value: 900_000_000, script: .payToPubkeyHash(alicePK)),
                    .init(value: 499_999_800, script: .payToPubkeyHash(alicePK)),
                ])

            var signer2 = TransactionSigner(tx: tx2, prevouts: [tx1.outs[5]])
            try signer2.sign(input: 0, with: aliceKey)
            tx2 = signer2.tx

            try await blockchain.addTransaction(tx2)
            #expect(await blockchain.mempool.count == 2)

            let block2 = try await blockchain.generateBlock(to: .payToPubkeyHash(alicePK))
            let coinbaseTx2 = block2.txs[0]

            let utxoSet2 = await blockchain.unspentOutputs

            let expectedUTXOSet2 = [
                coinbaseTx2.outpoint(0): UnspentOutput(coinbaseTx2.outs[0], height: 2, isCoinbase: true),
                tx1.outpoint(0): UnspentOutput(tx1.outs[0], height: 2),
                tx1.outpoint(1): UnspentOutput(tx1.outs[1], height: 2),
                tx1.outpoint(2): UnspentOutput(tx1.outs[2], height: 2),
                tx1.outpoint(3): UnspentOutput(tx1.outs[3], height: 2),
                tx1.outpoint(4): UnspentOutput(tx1.outs[4], height: 2),
                tx2.outpoint(0): UnspentOutput(tx2.outs[0], height: 2),
                tx2.outpoint(1): UnspentOutput(tx2.outs[1], height: 2),
                tx2.outpoint(2): UnspentOutput(tx2.outs[2], height: 2),
                tx2.outpoint(3): UnspentOutput(tx2.outs[3], height: 2),
                tx2.outpoint(4): UnspentOutput(tx2.outs[4], height: 2),
            ]

            #expect(utxoSet2.count == expectedUTXOSet2.count)
            #expect(utxoSet2 == expectedUTXOSet2)

            #expect(await blockchain.height == 2)

            try await blockchain.undoLastBlock()

            let utxoSet1_ = await blockchain.unspentOutputs
            #expect(utxoSet1_.count == expectedUTXOSet1.count)
            #expect(utxoSet1_ == expectedUTXOSet1)

            #expect(await blockchain.height == 1)
        }

        @Test func simpleReorg() async throws {
            let alice = try await BlockchainService(params: .swiftTesting)

            let bob = try await BlockchainService(params: .swiftTesting)

            let carol = try await BlockchainService(params: .swiftTesting)

            let aliceKey = SecretKey()
            let alicePK = aliceKey.publicKey

            let blockA = try await alice.generateBlock(to: .payToPubkeyHash(alicePK))

            try await bob.processBlock(blockA, immediate: true)
            try await carol.processBlock(blockA, immediate: true)

            let coinbaseTx = blockA.txs[0]
            var tx = Transaction(
                ins: [.init(outpoint: coinbaseTx.outpoint(0))],
                outs: [
                    .init(value: 4_999_999_900, script: .payToPubkeyHash(alicePK))
                ])

            var signer = TransactionSigner(tx: tx, prevouts: [coinbaseTx.outs[0]])
            try signer.sign(input: 0, with: aliceKey)
            tx = signer.tx

            try await alice.addTransaction(tx)

            let blockB = try await alice.generateBlock(to: .payToPubkeyHash(alicePK))
            try await carol.processBlock(blockB, immediate: true)

            #expect(await carol.tip == blockB.id)

            let blockBB = try await bob.generateBlock(to: .payToPubkeyHash(alicePK))
            try await carol.processBlock(blockBB, immediate: true)

            #expect(await carol.tip == blockB.id)

            let blockCC = try await bob.generateBlock(to: .payToPubkeyHash(alicePK))
            try await carol.processBlock(blockCC, immediate: true)

            #expect(await carol.tip == blockCC.id)

            let tips = await carol.chainTips

            let expectedTips: [ChainTipSummary] = [
                .init(tip: blockCC.id, height: 3, branchLength: 4, status: .active),
                .init(tip: blockB.id, height: 2, branchLength: 1, status: .stale),
            ]
            #expect(tips == expectedTips)
        }

        /// Makes the active chain switch twice. In the first reorg the last block become stale. Afterwards another reorganization reactivates it and two different blocks turn stale.
        @Test(arguments: [false, true]) func reReorg(persistence: Bool) async throws {
            let fm = FileManager.default
            let disambiguator = UInt.random(in: UInt.min...UInt.max)

            func dataDir(_ index: Int) throws -> FilePath {
                let url = fm.temporaryDirectory.appendingPathComponent(
                    disambiguator.description
                ) /*.appendingPathComponent(#fileID).appendingPathComponent(#function)*/.appendingPathComponent(
                    index.description)
                let path = FilePath(stringLiteral: url.relativePath)
                // print("FilePath string: \(path.string)") // Careful LLDB truncates this
                try? fm.removeItem(atPath: path.string)
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
                return path
            }

            let dataPath = persistence ? try dataDir(0) : nil
            let dataPath1 = persistence ? try dataDir(1) : nil
            let dataPath2 = persistence ? try dataDir(2) : nil

            defer {
                if let dataPath, let dataPath1, let dataPath2 {
                    try? fm.removeItem(atPath: dataPath.string)
                    try? fm.removeItem(atPath: dataPath1.string)
                    try? fm.removeItem(atPath: dataPath2.string)
                }
            }

            let satoshi = try await BlockchainService(
                params: .swiftTesting,
                config: persistence ? .init(dataLocation: .custom(path: dataPath!.string)) : .init())

            let alice = try await BlockchainService(
                params: .swiftTesting,
                config: persistence ? .init(dataLocation: .custom(path: dataPath1!.string)) : .init()
            )
            let bob = try await BlockchainService(
                params: .swiftTesting,
                config: persistence ? .init(dataLocation: .custom(path: dataPath2!.string)) : .init()
            )

            let satoshiKey = SecretKey()
            let satoshiID = satoshiKey.publicKey

            let aliceKey = SecretKey()
            let aliceID = aliceKey.publicKey

            let bobKey = SecretKey()
            let bobID = bobKey.publicKey

            let blockA = try await satoshi.generateBlock(to: .payToPubkeyHash(satoshiID)) // S: 5B, A: 0, B: 0
            let coinbaseTxA = blockA.txs[0]

            let expectedUTXOSetA = [
                coinbaseTxA.outpoint(0): UnspentOutput(coinbaseTxA.outs[0], height: 1, isCoinbase: true)
            ]

            #expect(await satoshi.unspentOutputs == expectedUTXOSetA)

            try await alice.processBlock(blockA, immediate: true)
            try await bob.processBlock(blockA, immediate: true)

            #expect(await alice.unspentOutputs == expectedUTXOSetA)
            #expect(await bob.unspentOutputs == expectedUTXOSetA)

            var tx1 = Transaction(
                ins: [.init(outpoint: coinbaseTxA.outpoint(0))],
                outs: [
                    .init(value: 9000, script: .payToPubkeyHash(aliceID)),
                    .init(value: 1000, script: .payToPubkeyHash(bobID)),
                ])

            var signer1 = TransactionSigner(tx: tx1, prevouts: [coinbaseTxA.outs[0]])
            try signer1.sign(input: 0, with: satoshiKey)
            tx1 = signer1.tx

            try await satoshi.addTransaction(tx1)
            try await alice.addTransaction(tx1)

            let blockB = try await alice.generateBlock(to: .payToPubkeyHash(satoshiID)) // S: 9B+, A: 9, B: 1
            let coinbaseTxB = blockB.txs[0]

            let expectedUTXOSetB = [
                coinbaseTxB.outpoint(0): UnspentOutput(coinbaseTxB.outs[0], height: 2, isCoinbase: true),
                tx1.outpoint(0): UnspentOutput(tx1.outs[0], height: 2, isCoinbase: false),
                tx1.outpoint(1): UnspentOutput(tx1.outs[1], height: 2, isCoinbase: false),
            ]
            #expect(await alice.unspentOutputs == expectedUTXOSetB)

            try await satoshi.processBlock(blockB, immediate: true)
            #expect(await satoshi.unspentOutputs == expectedUTXOSetB)

            var tx11 = Transaction(
                ins: [.init(outpoint: coinbaseTxA.outpoint(0))],
                outs: [
                    .init(value: 2000, script: .payToPubkeyHash(aliceID)),
                    .init(value: 8000, script: .payToPubkeyHash(bobID)),
                ])

            var signer11 = TransactionSigner(tx: tx11, prevouts: [coinbaseTxA.outs[0]])
            try signer11.sign(input: 0, with: satoshiKey)
            tx11 = signer11.tx

            try await bob.addTransaction(tx11)

            let blockBB = try await bob.generateBlock(to: .payToPubkeyHash(satoshiID)) // S: 9B+, A: 2, B: 8
            let coinbaseTxBB = blockBB.txs[0]

            let expectedUTXOSetBB = [
                coinbaseTxBB.outpoint(0): UnspentOutput(coinbaseTxBB.outs[0], height: 2, isCoinbase: true),
                tx11.outpoint(0): UnspentOutput(tx11.outs[0], height: 2, isCoinbase: false),
                tx11.outpoint(1): UnspentOutput(tx11.outs[1], height: 2, isCoinbase: false),
            ]
            #expect(await bob.unspentOutputs == expectedUTXOSetBB)

            var tx2 = Transaction(
                ins: [.init(outpoint: tx1.outpoint(0))],
                outs: [
                    .init(value: 6000, script: .payToPubkeyHash(aliceID)),
                    .init(value: 2900, script: .payToPubkeyHash(bobID)),
                ])

            var signer2 = TransactionSigner(tx: tx2, prevouts: [tx1.outs[0]])
            try signer2.sign(input: 0, with: aliceKey)
            tx2 = signer2.tx

            try await satoshi.addTransaction(tx2)
            try await alice.addTransaction(tx2)

            #expect(await satoshi.mempool.count == 1)
            #expect(await alice.mempool.count == 1)

            var tx22 = Transaction(
                ins: [.init(outpoint: tx11.outpoint(1))],
                outs: [
                    .init(value: 5000, script: .payToPubkeyHash(bobID)),
                    .init(value: 2900, script: .payToPubkeyHash(aliceID)),
                ])

            var signer22 = TransactionSigner(tx: tx22, prevouts: [tx11.outs[1]])
            try signer22.sign(input: 0, with: bobKey)
            tx22 = signer22.tx

            // try await satoshi.addTransaction(tx22)
            try await bob.addTransaction(tx22)

            #expect(await bob.mempool.count == 1)

            let blockCC = try await bob.generateBlock(to: .payToPubkeyHash(satoshiID))
            let coinbaseTxCC = blockCC.txs[0]

            #expect(await bob.mempool.count == 0)

            let expectedUTXOSetCC = [
                coinbaseTxBB.outpoint(0): UnspentOutput(coinbaseTxBB.outs[0], height: 2, isCoinbase: true),
                coinbaseTxCC.outpoint(0): UnspentOutput(coinbaseTxCC.outs[0], height: 3, isCoinbase: true),
                tx11.outpoint(0): UnspentOutput(tx11.outs[0], height: 2, isCoinbase: false),
                tx22.outpoint(0): UnspentOutput(tx22.outs[0], height: 3, isCoinbase: false),
                tx22.outpoint(1): UnspentOutput(tx22.outs[1], height: 3, isCoinbase: false),
            ]

            #expect(await bob.unspentOutputs == expectedUTXOSetCC)

            try await satoshi.processBlock(blockBB, immediate: true)
            #expect(await satoshi.mempool.count == 1)
            #expect(await satoshi.unspentOutputs == expectedUTXOSetB)

            try await satoshi.processHeaders([blockCC.header])
            #expect(await satoshi.unspentOutputs == expectedUTXOSetA)

            try await satoshi.processBlock(blockCC, immediate: true)
            #expect(await satoshi.mempool.count == 0)
            #expect(await satoshi.unspentOutputs == expectedUTXOSetCC)

            let blockC = try await alice.generateBlock(to: .payToPubkeyHash(satoshiID))
            let coinbaseTxC = blockC.txs[0]

            let blockD = try await alice.generateBlock(to: .payToPubkeyHash(satoshiID))
            let coinbaseTxD = blockD.txs[0]

            let expectedUTXOSetD = [
                coinbaseTxB.outpoint(0): UnspentOutput(coinbaseTxB.outs[0], height: 2, isCoinbase: true),
                coinbaseTxC.outpoint(0): UnspentOutput(coinbaseTxC.outs[0], height: 3, isCoinbase: true),
                coinbaseTxD.outpoint(0): UnspentOutput(coinbaseTxD.outs[0], height: 4, isCoinbase: true),
                tx1.outpoint(1): UnspentOutput(tx1.outs[1], height: 2, isCoinbase: false),
                tx2.outpoint(0): UnspentOutput(tx2.outs[0], height: 3, isCoinbase: false),
                tx2.outpoint(1): UnspentOutput(tx2.outs[1], height: 3, isCoinbase: false),
            ]

            #expect(await alice.unspentOutputs == expectedUTXOSetD)

            try await satoshi.processBlock(blockC, immediate: true)
            #expect(await satoshi.unspentOutputs == expectedUTXOSetCC)

            try await satoshi.processHeaders([blockD.header])
            #expect(await satoshi.unspentOutputs == expectedUTXOSetB)

            try await satoshi.processBlock(blockD, immediate: true)
            #expect(await satoshi.unspentOutputs == expectedUTXOSetD)

            let tips = await satoshi.chainTips

            let expectedTips: [ChainTipSummary] = [
                .init(tip: blockD.id, height: 4, branchLength: 5, status: .active),
                .init(tip: blockCC.id, height: 3, branchLength: 2, status: .stale),
            ]
            #expect(tips == expectedTips)

            await withTaskGroup {
                $0.addTask {
                    await satoshi.shutdown()
                    await alice.shutdown()
                    await bob.shutdown()
                }
            }
        }
    }
#endif
