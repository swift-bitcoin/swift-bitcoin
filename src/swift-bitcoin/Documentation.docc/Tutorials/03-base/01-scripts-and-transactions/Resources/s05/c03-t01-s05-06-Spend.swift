import ArgumentParser
import BitcoinBase
import BitcoinCrypto

enum SpendType: String, CaseIterable, ExpressibleByArgument {
    case legacy
    case segwit
}

struct Spend: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Build, sign and verify a transaction spending a P2PKH or P2WPKH output."
    )

    @Option(name: .shortAndLong, help: "Output type to spend: legacy (P2PKH) or segwit (P2WPKH).")
    var type: SpendType = .segwit

    func run() throws {
        let key = DemoKeys.alice
        let lockingScript: Script = switch type {
        case .legacy: .payToPubkeyHash(key.publicKey)
        case .segwit: .payToWitnessPubkeyHash(key.publicKey)
        }

        // A simulated previous transaction that funded Alice with 100,000 sats.
        let funding = Transaction(
            ins: [Transaction.Input(outpoint: .coinbase)],
            outs: [TransactionOutput(value: 100_000, script: lockingScript)]
        )
        let prevout = funding.outs[0]
        let outpoint = funding.outpoint(0)

        // Spend it to Bob, leaving 1,000 sats as a fee.
        var tx = Transaction(
            version: .v2,
            ins: [Transaction.Input(outpoint: outpoint)],
            outs: [TransactionOutput(value: 99_000, script: .payToWitnessPubkeyHash(DemoKeys.bob.publicKey))]
        )
        let fee = prevout.value - tx.valueOut

        let sighash: [UInt8] = switch type {
        case .legacy:
            try tx.legacySignatureHash(input: 0, sighashType: .all, scriptCode: prevout.script)
        case .segwit:
            try tx.segwitSignatureHash(input: 0, sighashType: .all, prevout: prevout)
        }

        let signature = ECDSASignature.Extended(
            key.ecdsaSignature(forHash: sighash), sighashType: .all
        ).serialized

        let pubkeyBytes = key.publicKey.compressedRepresentation
        switch type {
        case .legacy:
            tx.ins[0].script = [.pushBytes(signature), .pushBytes(pubkeyBytes)]
        case .segwit:
            tx.ins[0].witness = [signature, pubkeyBytes]
        }

        print("Outpoint: \(outpoint.txID):\(outpoint.out)")
        print("Fee: \(fee.satoshis) sats")
        print("Sighash: \(Base16.encode(sighash))")
        print("Signature + sighash type: \(Base16.encode(signature))")
        print("scriptSig: \(tx.ins[0].script.asm())")
        print("Witness items: \(tx.ins[0].witness.stack.count)")
        print("txid: \(tx.id)")
        print("wtxid: \(tx.witnessID)")
        print("Weight: \(tx.weight), vsize: \(tx.virtualSize)")
        print("Serialized: \(Base16.encode(tx.serialized))")

        let decoded = try Transaction(tx.serialized)
        print("Round-trip equal: \(decoded == tx)")

        try decoded.verifyScripts(prevouts: [prevout], config: .standard)
        print("Verification with .standard: passed")

        var tampered = decoded
        tampered.outs[0].value -= 1
        do {
            try tampered.verifyScripts(prevouts: [prevout], config: .standard)
            print("Tampered transaction unexpectedly passed verification")
        } catch {
            switch error {
            case .scriptFailure(let input, let scriptError):
                print("Tampered transaction rejected at input \(input): \(scriptError)")
            case .prevoutsMismatch:
                print("Tampered transaction rejected: prevouts mismatch")
            }
        }
    }
}
