import ArgumentParser
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Addresses: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Derive addresses for a key's three script types.")

    @Option(help: "The master key's seed in hexadecimal.")
    var seedHex: String = "000102030405060708090a0b0c0d0e0f"

    @Option(help: "The derivation path, such as 84h/0h/0h/0/0.")
    var path: String = "84h/0h/0h/0/0"

    @Option(help: "The network the addresses are for.")
    var network: Network = .mainnet

    enum Network: String, CaseIterable, ExpressibleByArgument {
        case mainnet, testnet, regtest, signet

        var walletNetwork: WalletNetwork {
            switch self {
            case .mainnet: .mainnet
            case .testnet: .testnet
            case .regtest: .regtest
            case .signet: .signet
            }
        }
    }

    func run() throws {
        let steps = try Derive.parse(path: path)
        let seed: [UInt8]
        do {
            seed = try Base16.decode(seedHex)
        } catch {
            throw ValidationError("The seed is not valid hexadecimal.")
        }
        var key: ExtendedKey
        do {
            key = try ExtendedKey(seed: seed)
        } catch {
            throw ValidationError("Invalid seed: \(error)")
        }
        for step in steps {
            key = try key.derived(at: step.index, hardened: step.isHardened)
        }
        let publicKey = key.publicKey

        print("Path: m/\(path)")
        print("Network: \(network.rawValue)")

        let legacy = LegacyAddress(publicKey, network: network.walletNetwork)
        print("P2PKH:", legacy.description)

        let segwit = SegwitAddress(publicKey, network: network.walletNetwork)
        print("P2WPKH:", segwit.description)

        let taproot = TaprootAddress(publicKey, network: network.walletNetwork)
        print("P2TR:", taproot.description)

        let decoded = SegwitAddress(segwit.description)
        print("Decoded P2WPKH hash:", decoded.map { Base16.encode($0.hash) } ?? "nil")
    }
}
