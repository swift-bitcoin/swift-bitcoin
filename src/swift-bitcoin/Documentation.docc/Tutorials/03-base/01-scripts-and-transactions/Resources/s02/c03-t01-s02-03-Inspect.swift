import ArgumentParser
import BitcoinBase
import BitcoinCrypto

struct Inspect: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Inspect a serialized Bitcoin script."
    )

    @Argument(help: "Script bytes in hexadecimal.")
    var hex: String

    func run() throws(ValidationError) {
        guard let bytes = try? Base16.decode(hex) else {
            throw ValidationError("Invalid hexadecimal string.")
        }

        let script = Script(bytes)
        print("Assembly: \(script.asm())")
        print("Operations: \(script.ops.count)")
        print("Size: \(script.serialized.count) bytes")
        print("Hex: \(Base16.encode(script.serialized))")
        if !script.unparsable.isEmpty {
            print("Unparsable bytes: \(Base16.encode(script.unparsable))")
        }
    }
}
