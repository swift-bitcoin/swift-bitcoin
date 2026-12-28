import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import Foundation

struct Tapscript: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Spend a Taproot output through a script path: one of two leaves.")

    @Option(help: "The leaf to spend through: 0 for Bob's key, 1 for Carol's.")
    var leaf: Int = 0

    func run() throws {
        let internalKey = DemoKeys.alice.publicKey
        let bobScript = Script([.pushBytes(DemoKeys.bob.publicKey.xOnlyRepresentation), .checkSig])
        let carolScript = Script([.pushBytes(DemoKeys.carol.publicKey.xOnlyRepresentation), .checkSig])

        // The tree: a branch with a leaf per signer, keyed by the merkle root in the output key.
        let tree = TapscriptTree.branch(.leaf(.init(bobScript)), .leaf(.init(carolScript)))
        let lockingScript = Script.payToTaproot(internalKey: internalKey, script: tree)
        let funding = Workflow.funding(paying: lockingScript)
        let prevout = funding.outs[0]
        print("Funding txid:", funding.id)
        print("Output script:", prevout.script.asm())
        print("Leaves in tree:", tree.leaves.count)

        var tx = Workflow.unsigned(spending: funding)

        // The control block proves the leaf belongs to the tree the output key commits to.
        guard let controlBlock = tree.controlBlock(forLeafAt: leaf, internalKey: internalKey) else {
            throw ValidationError("No control block for leaf \(leaf).")
        }
        let leafScript = tree.leaves[leaf].script
        let signer = leaf == 0 ? DemoKeys.bob : DemoKeys.carol
        print("Spending leaf \(leaf) with", leaf == 0 ? "Bob's" : "Carol's", "key")
        print("Control block:", Base16.encode(controlBlock.serialized))

        print("Signature: (next step)")
    }
}
