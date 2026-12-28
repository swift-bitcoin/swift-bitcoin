import BitcoinBase
import BitcoinCrypto
import BitcoinPSBT
import BitcoinWallet
import Foundation

/// The two funding parties and their deterministic wallets.
enum Parties {
    /// Alice's master key: seed of 32 bytes of `1`.
    static let aliceMaster = try! ExtendedKey(seed: [UInt8](repeating: 1, count: 32))
    /// Bob's master key: seed of 32 bytes of `2`.
    static let bobMaster = try! ExtendedKey(seed: [UInt8](repeating: 2, count: 32))

    /// Each party's funding output: 100,000 sats to the first key of m/84h/0h/0/0.
    struct Funding {
        let master: ExtendedKey
        let account: ExtendedKey
        let key: ExtendedKey
        let transaction: Transaction
        let prevout: TransactionOutput
    }

    static func funding(master: ExtendedKey) throws -> Funding {
        // m/84h/0h/0/0: the account, the receive chain, and the first index.
        let account = try master.derived(at: 84, hardened: true).derived(at: 0, hardened: true)
        let chain = try account.derived(at: 0)
        let key = try chain.derived(at: 0)
        let prevout = TransactionOutput(
            value: 100_000, script: .payToWitnessPubkeyHash(key.publicKey))
        let transaction = Transaction(ins: [.init(outpoint: .coinbase)], outs: [prevout])
        return Funding(master: master, account: account, key: key, transaction: transaction, prevout: prevout)
    }

    static var alice: Funding { get throws { try funding(master: aliceMaster) } }
    static var bob: Funding { get throws { try funding(master: bobMaster) } }

    /// The shared payment: 97,500 sats to Carol's P2WPKH key (secret key `3`); with two of them the
    /// transaction leaves a 5,000 sat fee.
    static let carolKey = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [3])!
    static var carolOutput: TransactionOutput {
        .init(value: 97_500, script: .payToWitnessPubkeyHash(carolKey.publicKey))
    }
}
