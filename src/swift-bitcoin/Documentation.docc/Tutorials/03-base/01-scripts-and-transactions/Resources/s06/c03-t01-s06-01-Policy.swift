import ArgumentParser
import BitcoinBase
import BitcoinCrypto

struct Policy: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Compare consensus and standard-policy script verification flags."
    )

    func run() throws {
        let key = DemoKeys.alice
        let scriptPubKey = Script.payToPubkeyHash(key.publicKey)
        let funding = Transaction(
            ins: [Transaction.Input(outpoint: .coinbase)],
            outs: [TransactionOutput(value: 100_000, script: scriptPubKey)]
        )
        let prevout = funding.outs[0]

        var tx = Transaction(
            ins: [Transaction.Input(outpoint: funding.outpoint(0))],
            outs: [TransactionOutput(value: 99_000, script: scriptPubKey)]
        )
        let hash = try tx.legacySignatureHash(input: 0, sighashType: .all, scriptCode: prevout.script)
        let signature = ECDSASignature.Extended(
            key.ecdsaSignature(forHash: hash), sighashType: .all
        ).serialized

        // Push the 33-byte key with OP_PUSHDATA1 instead of its minimal 1-byte length prefix.
        tx.ins[0].script = [
            .pushBytes(signature),
            .pushData1(key.publicKey.compressedRepresentation),
        ]

        for (label, config) in [("mandatory", ScriptConfig.mandatory), ("standard", ScriptConfig.standard)] {
            do {
                try tx.verifyScripts(prevouts: [prevout], config: config)
                print("ScriptConfig.\(label): accepted")
            } catch {
                print("ScriptConfig.\(label): rejected: \(error)")
            }
        }
    }
}
