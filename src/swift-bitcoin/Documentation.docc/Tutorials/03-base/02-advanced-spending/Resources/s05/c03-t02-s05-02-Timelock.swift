import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import Foundation

struct Timelock: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Spend a timelocked P2WSH output: absolute (CLTV) or relative (CSV).")

    @Option(help: "The timelock kind: cltv (a block height) or csv (a number of blocks).")
    var type: TimelockType = .cltv

    @Option(help: "The lock parameter: a block height for CLTV, a block count for CSV.")
    var value: Int = 500_000

    @Flag(help: "Skip satisfying the lock, to watch verification fail.")
    var early = false

    enum TimelockType: String, CaseIterable, ExpressibleByArgument {
        case cltv, csv
    }

    func run() throws {
        // The timelocked script: <n> OP_CLTV/OP_CSV OP_DROP <Alice's key> OP_CHECKSIG.
        let op: Script.Operation = type == .cltv ? .checkLocktimeVerify : .checkSequenceVerify
        let timelockScript = Script([
            .encodeMinimally(value), op, .drop,
            .pushBytes(DemoKeys.alice.publicKey.compressedRepresentation), .checkSig,
        ])
        print("Timelock script:", timelockScript.asm())

        let lockingScript = Script.payToWitnessScriptHash(timelockScript)
        let funding = Workflow.funding(paying: lockingScript)
        let prevout = funding.outs[0]
        print("Funding txid:", funding.id)

        // CLTV needs a non-final input sequence and the transaction's lock time set;
        // CSV needs the input's sequence to carry the relative lock.
        let locktime = Transaction.Locktime(rawValue: type == .cltv && !early ? value : 0)!
        let sequence: Transaction.Input.Sequence =
            Transaction.Input.Sequence(
                rawValue: type == .csv && !early ? value : 0xffff_fffe)!

        var tx = Workflow.unsigned(spending: funding, locktime: locktime, sequence: sequence)
        print(type == .cltv ? "Transaction locktime:" : "Input sequence:", type == .cltv ? locktime.rawValue : tx.ins[0].sequence.rawValue)

        let signature = try Workflow.ecdsaSegwit(tx, key: DemoKeys.alice, scriptCode: timelockScript, prevout: prevout)
        tx.ins[0].witness = .init([signature, timelockScript.serialized])

        print("Witness items:", tx.ins[0].witness.stack.count)
        print("Signed txid:", tx.id)
        Workflow.verify(tx, prevout: prevout)
    }
}
