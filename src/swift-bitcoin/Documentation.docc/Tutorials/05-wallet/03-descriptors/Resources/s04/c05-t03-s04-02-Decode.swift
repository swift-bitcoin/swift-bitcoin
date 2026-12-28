import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Decode: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Infer the descriptor of an output script.")

    @Argument(help: "The script bytes in hexadecimal. Defaults to three demo scripts.")
    var scriptHex: String?

    func run() throws {
        if let scriptHex {
            let bytes: [UInt8]
            do {
                bytes = try Base16.decode(scriptHex)
            } catch {
                throw ValidationError("The input is not valid hexadecimal.")
            }
            let script = try Script(bytes)
            try Self.decode(script)
            return
        }
        // A Taproot output: the output key is in the script, so the descriptor keeps it.
        try Self.decode(.payToTaproot(internalKey: DemoKeys.alice.publicKey))
        // A bare 2-of-2 multisig: the keys are in the script.
        try Self.decode(Script.payToMultisig(2, of: [DemoKeys.alice.publicKey, DemoKeys.bob.publicKey])!)
        // A P2PKH output: only the hash is known — the descriptor falls back to the address.
        try Self.decode(.payToPubkeyHash(DemoKeys.alice.publicKey))
    }

    static func decode(_ script: Script) throws {
        let inferred = Descriptor(script)
        print("Script:", script.asm())
        print("Descriptor:", inferred.body)
    }
}

/// Fixed demo keys so every run produces identical scripts.
enum DemoKeys {
    /// Secret key `1`: 31 zero bytes followed by a `1` byte.
    static let alice = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [1])!
    /// Secret key `2`.
    static let bob = SecretKey(rawRepresentation: [UInt8](repeating: 0, count: 31) + [2])!
}
