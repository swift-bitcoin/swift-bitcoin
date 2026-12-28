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

        print("Signature: (next step)")
    }
}
