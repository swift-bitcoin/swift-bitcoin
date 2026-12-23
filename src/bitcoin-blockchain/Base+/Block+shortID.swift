import BinaryParsing
import Crypto

public import struct BitcoinBase.Block
public import struct BitcoinBase.BlockHash // Internal
public import struct BitcoinBase.Transaction // Internal
public import func BitcoinBase.calculateMerkleRoot // Internal
import typealias BitcoinCrypto.SHA256
import struct Foundation.Date
import typealias Foundation.TimeInterval

extension Block {
    /// The first block of the network that `params` describes.
    public static func genesis(_ params: ConsensusParams) -> Self {
        let genesisTx = Transaction.genesis(params.genesisTxParams)
        let target = params.genesisBlockTarget
        // TODO: Validate the genesis header fields when consensus parameters are created (Blockchain API pass).
        guard
            let genesisBlock = Block(
                version: 1,
                previous: BlockHash.zero,
                merkleRoot: calculateMerkleRoot([genesisTx]),
                time: Date(timeIntervalSince1970: TimeInterval(params.genesisBlockTime)),
                compactTarget: target,
                nonce: params.genesisBlockNonce,
                txs: [genesisTx])
        else { preconditionFailure("The consensus parameters' genesis header fields are out of range") }
        return genesisBlock
    }

    // var work: DifficultyTarget { .getWork(target) }
}

/// BIP152: Short transaction identifier implementation. See [https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki#short-transaction-ids].
extension Block {
    func shortTransactionIDParams(nonce: UInt64) -> (first: UInt64, second: UInt64) {
        // single-SHA256 hashing the block header with the nonce appended (in little-endian)
        var hasher = SHA256()
        hasher.update(bytes: data(binaryFormat: .headerOnly).span.bytes)
        var nonceLE = nonce.littleEndian
        withUnsafeBytes(of: &nonceLE) { unsafe hasher.update(bufferPointer: $0) }
        let headerHash = hasher.finalize()

        // Running SipHash-2-4 with the input being the transaction ID and the keys (k0/k1) set to the first two little-endian 64-bit integers from the above hash, respectively.
        return unsafe headerHash.withUnsafeBytes { raw in
            (
                UInt64(littleEndian: unsafe raw.loadUnaligned(fromByteOffset: 0, as: UInt64.self)),
                UInt64(littleEndian: unsafe raw.loadUnaligned(fromByteOffset: 8, as: UInt64.self))
            )
        }
    }

    package func shortTransactionIDs(nonce: UInt64, dropIndices: [Int]) -> [UInt64] {
        let (first, second) = shortTransactionIDParams(nonce: nonce)
        let txs = txs.enumerated().compactMap { i, tx in
            dropIndices.contains(i) ? nil : tx
        }
        return txs.map { tx in tx.shortID(first: first, second: second) }
    }
}
