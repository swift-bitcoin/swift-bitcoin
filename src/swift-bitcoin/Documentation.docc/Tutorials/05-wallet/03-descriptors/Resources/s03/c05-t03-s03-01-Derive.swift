import ArgumentParser
import BitcoinBase
import BitcoinWallet
import Foundation

struct Derive: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Split a multipath descriptor and derive addresses at each index.")

    @Option(help: "The descriptor family to derive: wpkh or tr.")
    var type: Family = .wpkh

    @Option(help: "How many indices to derive.")
    var count: Int = 3

    enum Family: String, CaseIterable, ExpressibleByArgument {
        case wpkh, tr
    }

    func run() throws {
        let source = try type == .wpkh ? Demo.wpkhPrivate : Demo.trPrivate
        let descriptor = try Descriptor(parsing: source)
        print("Descriptor:", descriptor.description)

        let target = descriptor.singlePathDescriptors[0]
        for index in 0..<count {
            let derived = target.derived(at: index)
            guard let script = derived.outputScript else {
                throw ValidationError("No single output at index \(index).")
            }
            print("Index \(index):", script.asm())
        }
    }
}
