import ArgumentParser
import BitcoinBase
import BitcoinWallet
import Foundation

struct Describe: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Describe the demo descriptor: keys, script and address.")

    func run() throws {
        let account1 = try Workflow.account1
        let account2 = try Workflow.account2
        print("Account 1 xprv:", account1)
        print("Account 2 xprv:", account2)

        let descriptor = try Workflow.descriptor
        print("Descriptor:", descriptor.description)
    }
}
