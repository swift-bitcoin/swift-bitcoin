import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Spend: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Build, sign and verify a single-key spend for any script type.")

    @Option(help: "The output type to spend: legacy, segwit or taproot.")
    var type: SpendType = .segwit

    enum SpendType: String, CaseIterable, ExpressibleByArgument {
        case legacy, segwit, taproot
    }

    func run() throws {
        let alice = DemoKeys.alice
        let bob = DemoKeys.bob

        let lockingScript: Script = switch type {
        case .legacy: .payToPubkeyHash(alice.publicKey)
        case .segwit: .payToWitnessPubkeyHash(alice.publicKey)
        case .taproot: .payToTaproot(internalKey: alice.publicKey)
        }

        // A simulated funding transaction paying Alice 100,000 sats.
        let funding = Transaction(
            version: .v1,
            ins: [.init(outpoint: .coinbase)],
            outs: [.init(value: 100_000, script: lockingScript)])
        let prevout = funding.outs[0]
        let outpoint = funding.outpoint(0)
        print("Funding txid:", funding.id)
        print("Outpoint:", "\(outpoint.txID):\(outpoint.out)")
        print("Prevout script:", prevout.script.asm())

        // The unsigned spend pays Bob 99,000 sats; the difference is the fee.
        let tx = Transaction(
            version: .v2,
            ins: [.init(outpoint: outpoint)],
            outs: [.init(value: 99_000, script: .payToPubkeyHash(bob.publicKey))])
        print("Unsigned txid:", tx.id)
    }
}
