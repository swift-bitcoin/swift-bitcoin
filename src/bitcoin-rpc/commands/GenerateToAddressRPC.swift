import BitcoinBase
import BitcoinCrypto
import BitcoinWallet

package import class BitcoinBlockchain.BlockchainService
package import struct JSONRPC.GenerateToAddressRPC
package import struct JSONRPC.JSONRPCResponse

extension GenerateToAddressRPC {
    /// Request must contain single package key ( hex string) parameter.
    package func run(blockchain: BlockchainService) async throws(JSONRPCResponse.Error) -> [String] {
        guard params.blocks >= 1 else {
            throw .init(.invalidParams, "Parameter <blocks> must be an integer between 1 and \(Int.max).")
        }
        guard let address = Address(params.address) else {
            throw .init(.invalidParams, "Address '\(params.address)' is invalid.")
        }

        if let maxTries = params.maxTries {
            guard maxTries > 0 else {
                throw .init(.invalidParams, "Parameter <maxTries> must be an integer between 1 and \(Int.max).")
            }
        }

        let chain = await blockchain.params.chain
        guard address.isCompatible(withChain: chain) else {
            throw .init(.invalidParams, "Address network incompatible with '\(chain)' chain.")
        }
        do {
            let blockIDs = try await blockchain.generateBlocks(
                params.blocks, to: address.script,
                maxTries: params.maxTries ?? BlockchainService.Config.defaultMaxTries)
            return blockIDs.map { $0.displayHex }
        } catch {
            throw .init(.other, "Block generation failed: \(error).")
        }
    }
}

extension Address {
    /// Whether the address is for a chain identifier of `ConsensusParams`, such as `mainnet` or `testnet4`.
    fileprivate func isCompatible(withChain chain: String) -> Bool {
        // TODO-043: Model signet explicitly in address/network handling
        switch network {
        case .mainnet: chain == "mainnet"
        // Legacy addresses decode as testnet on every test network.
        case .testnet:
            if case .legacy = self { chain != "mainnet" } else { chain == "testnet" || chain == "testnet4" }
        case .regtest: !["mainnet", "testnet", "testnet4"].contains(chain)
        case .signet: false
        }
    }
}
