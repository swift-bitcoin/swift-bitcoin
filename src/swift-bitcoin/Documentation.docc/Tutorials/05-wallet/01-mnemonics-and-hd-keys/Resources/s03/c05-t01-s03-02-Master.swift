import ArgumentParser
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Master: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Create a BIP32 master key from a seed.")

    @Option(help: "The seed in hexadecimal (16 to 64 bytes).")
    var seedHex: String = "000102030405060708090a0b0c0d0e0f"

    func run() throws {
        let seed: [UInt8]
        do {
            seed = try Base16.decode(seedHex)
        } catch {
            throw ValidationError("The seed is not valid hexadecimal.")
        }
        let master: ExtendedKey
        do {
            master = try ExtendedKey(seed: seed)
        } catch {
            throw ValidationError("Invalid seed: \(error)")
        }
        print("Seed:", Base16.encode(seed))
        print("Master xprv:", master.serialized)
        print("Master xpub:", master.neutered.serialized)
        print("Fingerprint:", master.fingerprint.description)
        print("Depth:", master.depth)
        print("Index:", master.index)
        print("Parent fingerprint:", master.parentFingerprint.description)

        let decoded = try ExtendedKey(master.serialized)
        print("Round-trip valid:", decoded == master)
    }
}
