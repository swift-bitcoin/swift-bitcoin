# ``BitcoinBlockchain``

@Metadata {
    @DisplayName("Bitcoin Blockchain")
    @TitleHeading("Swift Bitcoin Module")
}

Bitcoin service layer namely transaction blocks, block headers, transaction memory pool (_mempool_) and coins (UTXO set).

## Overview

> Modules: [Swift Bitcoin][swiftbitcoin] | [Crypto][crypto] | [Base][base] | [Miniscript][miniscript] | [Miniscript Builder][miniscriptbuilder] | [Wallet][wallet] | [PSBT][psbt] | Blockchain | [Transport][transport] | [RPC][rpc] | [Utility (bcutil)][bcutil] | [Node (bcnode)][bcnode]

A ``BlockchainService`` keeps a chain of blocks for one network. It validates headers and blocks, follows the
chain with the most work through reorganizations, keeps the UTXO set and a mempool of transactions waiting to be
mined, and on test networks generates blocks.

```swift
import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto

let secretKey = SecretKey()
let script = Script.payToPubkeyHash(secretKey.publicKey)

// A regtest blockchain kept in memory.
let blockchain = try await BlockchainService()

// Mine 101 blocks, so the first block's coinbase output can be spent.
let blockIDs = try await blockchain.generateBlocks(101, to: script)
let firstBlock = await blockchain.block(for: blockIDs[0])!

// The coinbase output is in the UTXO set.
let outpoint = firstBlock.txs[0].outpoint(0)
let coin = try await blockchain.unspentOutput(for: outpoint)!
print(coin.output.value) // 50 bitcoin, in satoshis

// Submit a transaction that spends it, signed with BitcoinWallet's TransactionSigner.
try await blockchain.addTransaction(signedTx)

// Mine it.
let block = try await blockchain.generateBlock(to: script)
assert(block.txs[1] == signedTx)
```

Block files and indexes are kept in memory unless ``BlockchainService/Config`` names a data directory. Peers send
blocks and transactions to ``BlockchainService/processBlock(_:)`` and ``BlockchainService/addTransaction(_:)``;
the `BitcoinTransport` module does that for a node.

## Topics

### Essentials

- ``BlockchainService``
- ``ConsensusParams``
- ``BlockchainError``
- <doc:Design>

### Blocks

- ``BlockInfo``
- ``ChainTipSummary``
- ``ValidationStatus``
- ``BlockUpdate``

### Coins

- ``UnspentOutput``

### Mempool

- ``MempoolEntry``
- ``TransactionValidationError``
- ``PolicyViolation``

<!-- links -->

[swiftbitcoin]: /documentation/swiftbitcoin
[crypto]: /documentation/bitcoincrypto
[base]: /documentation/bitcoinbase
[miniscript]: /documentation/bitcoinminiscript
[miniscriptbuilder]: /documentation/bitcoinminiscriptbuilder
[wallet]: /documentation/bitcoinwallet
[psbt]: /documentation/bitcoinpsbt
[blockchain]: /documentation/bitcoinblockchain
[transport]: /documentation/bitcointransport
[rpc]: /documentation/bitcoinrpc
[bcnode]: /documentation/bitcoinnode
[bcutil]: /documentation/bitcoinutility
