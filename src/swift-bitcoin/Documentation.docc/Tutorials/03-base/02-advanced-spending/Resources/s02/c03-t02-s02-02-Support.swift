import BitcoinBase
import BitcoinCrypto
import Foundation

/// The simulated funding transaction and unsigned spend shared by every subcommand.
enum Workflow {
    /// A one-input funding transaction paying `lockingScript` 100,000 satoshis.
    static func funding(paying lockingScript: Script) -> Transaction {
        Transaction(
            version: .v1,
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 100_000, script: lockingScript)])
    }

    /// The unsigned spend of the funding output, paying Bob 99,000 satoshis.
    static func unsigned(
        spending funding: Transaction,
        locktime: Transaction.Locktime = Transaction.Locktime(rawValue: 0)!,
        sequence: Transaction.Input.Sequence = Transaction.Input.Sequence(rawValue: 0xffff_fffe)!
    ) -> Transaction {
        Transaction(
            version: .v2,
            locktime: locktime,
            ins: [.init(outpoint: funding.outpoint(0), sequence: sequence)],
            outs: [.init(value: 99_000, script: .payToPubkeyHash(DemoKeys.bob.publicKey))])
    }

    /// Verifies a transaction against a funding output, printing the outcome.
    static func verify(_ tx: Transaction, prevout: TransactionOutput) {
        do {
            try tx.verifyScripts(prevouts: [prevout], config: .standard)
            print("Verification: passed")
        } catch {
            print("Verification: failed (\(error))")
        }
    }

    /// A deterministic ECDSA signature of `tx`'s input 0 for `key`, over the legacy script code.
    static func ecdsa(_ tx: Transaction, key: SecretKey, scriptCode: Script) throws -> [UInt8] {
        let sighash = try tx.legacySignatureHash(input: 0, sighashType: .all, scriptCode: scriptCode)
        return ECDSASignature.Extended(key.ecdsaSignature(forHash: sighash), sighashType: .all).serialized
    }

    /// A deterministic ECDSA signature of `tx`'s input 0 for `key`, over a BIP143 script code and prevout.
    static func ecdsaSegwit(_ tx: Transaction, key: SecretKey, scriptCode: Script, prevout: TransactionOutput) throws -> [UInt8] {
        let sighash = try tx.segwitSignatureHash(input: 0, sighashType: .all, scriptCode: scriptCode, prevout: prevout)
        return ECDSASignature.Extended(key.ecdsaSignature(forHash: sighash), sighashType: .all).serialized
    }
}
