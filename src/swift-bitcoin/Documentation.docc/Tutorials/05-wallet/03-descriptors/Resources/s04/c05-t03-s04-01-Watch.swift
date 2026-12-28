import ArgumentParser
import BitcoinWallet
import Foundation

struct Watch: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Compare the private and public (watch-only) forms of the demo descriptor.")

    func run() throws {
        let priv = try Descriptor(parsing: Demo.wpkhPrivate)
        let pub = try Descriptor(parsing: Demo.wpkhPublic)
        print("Private form:", priv.body)
        print("Public form:", pub.body)

        // The demo descriptor is multipath: derive through its receiving branch.
        let privAt0 = priv.singlePathDescriptors[0].derived(at: 0)
        let pubAt0 = pub.singlePathDescriptors[0].derived(at: 0)
        print("Output scripts match:", privAt0.outputScript == pubAt0.outputScript)
        print("Addresses match:", privAt0.address()?.description == pubAt0.address()?.description)

        // A ranged descriptor stands for many keys; at a concrete index the private form
        // has the secret key and the public form doesn't — that's watch-only.
        print("At index 0, private form can sign:", privAt0.keys.compactMap(\.secretKey).count, "of", privAt0.keys.count, "keys")
        print("At index 0, public form can sign:", pubAt0.keys.compactMap(\.secretKey).count, "of", pubAt0.keys.count, "keys")
    }
}
