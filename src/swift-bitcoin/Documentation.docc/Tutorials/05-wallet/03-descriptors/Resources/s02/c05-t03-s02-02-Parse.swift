import ArgumentParser
import BitcoinWallet
import Foundation

struct Parse: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Parse a descriptor, verifying its checksum, and report its keys.")

    @Argument(help: "The descriptor string, with or without its #checksum. Defaults to the demo descriptor.")
    var descriptor: String?

    func run() throws {
        let source = try descriptor ?? Demo.wpkhPublic
        let parsed = try Descriptor(parsing: source)
        print("Descriptor:", parsed.description)
        print("Body:", parsed.body)
        print("Checksum:", Descriptor.checksum(parsed.body) ?? "invalid")

        print("(more in the next step)")
    }
}
