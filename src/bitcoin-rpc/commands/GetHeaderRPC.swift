import BitcoinBase
import BitcoinCrypto
import Foundation

package import class BitcoinBlockchain.BlockchainService
package import struct JSONRPC.GetHeaderRPC
package import struct JSONRPC.JSONRPCResponse

extension GetHeaderRPC {
    package func run(blockchain: BlockchainService) async throws(JSONRPCResponse.Error) -> Result {
        guard let blockID = BlockHash(displayHex: params.blockID) else {
            throw .init(.invalidParams, "Invalid block hash.")
        }
        guard let block = await blockchain.header(for: blockID) else {
            throw .init(.invalidParams, "Block not found.")
        }
        guard let info = await blockchain.blockInfo(for: blockID) else {
            throw .init(.internalError, "Failed to get blockchain information for block.")
        }

        let blockVersionData = withUnsafeBytes(of: Int32(block.version).bigEndian) { unsafe Array($0) }
        let blockTargetData = withUnsafeBytes(of: UInt32(block.compactTarget).bigEndian) { unsafe Array($0) }

        return .init(
            id: block.id.displayHex,
            confirmations: info.confirmations,
            status: info.status.description,
            height: info.height,
            version: block.version,
            versionHex: blockVersionData.hex, // verion as hex string
            merkleRoot: block.merkleRoot.displayHex,
            time: Int(block.time.timeIntervalSince1970),
            medianTime: Int(info.medianTime.timeIntervalSince1970),
            nonce: block.nonce,
            bits: blockTargetData.hex, // block.compactTarget as hex
            difficulty: info.difficulty, // block.difficulty as double
            chainwork: info.chainwork.description,
            previous: block.previous.displayHex,
            nextBlock: info.next?.displayHex
        )
    }
}
