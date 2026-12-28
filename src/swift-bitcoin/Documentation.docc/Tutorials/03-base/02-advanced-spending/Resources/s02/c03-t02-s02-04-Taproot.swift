import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import Foundation

struct Taproot: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Spend a Taproot output through the key path.")

    func run() throws {
        // The funding output pays Alice's Taproot output key, with no script tree.
        let internalKey = DemoKeys.alice.publicKey
        let lockingScript = Script.payToTaproot(internalKey: internalKey)
        let funding = Workflow.funding(paying: lockingScript)
        let prevout = funding.outs[0]
        print("Funding txid:", funding.id)
        print("Output script:", prevout.script.asm())

        // The unsigned spend.
        var tx = Workflow.unsigned(spending: funding)
        print("Unsigned txid:", tx.id)

        // The BIP341 key-path signature hash; `nil` sighash type means SIGHASH_DEFAULT.
        let sighash = try tx.taprootSignatureHash(input: 0, sighashType: nil, prevouts: [prevout])
        print("Sighash:", Base16.encode(sighash))

        // The taproot secret key is the internal key tweaked by the same tree hash —
        // with no tree, an empty merkle root.
        let signature = DemoKeys.alice.taprootSecretKey().schnorrSignature(forHash: sighash)
        let sigData = SchnorrSignature.Extended(signature).serialized
        print("Signature bytes (SIGHASH_DEFAULT has no type byte):", sigData.count)

        // Key path spends put the bare signature in the witness.
        tx.ins[0].witness = .init([sigData])

        print("Signed txid:", tx.id)
        print("Witness items:", tx.ins[0].witness.stack.count)
        Workflow.verify(tx, prevout: prevout)
    }
}
