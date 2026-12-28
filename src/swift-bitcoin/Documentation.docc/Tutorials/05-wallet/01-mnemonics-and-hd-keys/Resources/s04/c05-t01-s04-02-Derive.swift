import ArgumentParser
import BitcoinCrypto
import BitcoinWallet
import Foundation

struct Derive: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Derive a descendant key from a master key, one BIP32 step at a time.")

    @Argument(help: "The derivation path, such as 0h/1/2h/2 (optionally prefixed with m/).")
    var path: String

    @Option(help: "The master key's seed in hexadecimal.")
    var seedHex: String = "000102030405060708090a0b0c0d0e0f"

    func run() throws {
        let steps = try Derive.parse(path: path)
        let seed: [UInt8]
        do {
            seed = try Base16.decode(seedHex)
        } catch {
            throw ValidationError("The seed is not valid hexadecimal.")
        }
        var key: ExtendedKey
        do {
            key = try ExtendedKey(seed: seed)
        } catch {
            throw ValidationError("Invalid seed: \(error)")
        }
        print("Master fingerprint:", key.fingerprint.description)

        var current = "m"
        for step in steps {
            do {
                key = try key.derived(at: step.index, hardened: step.isHardened)
            } catch {
                throw ValidationError("Derivation failed: \(error)")
            }
            current += "/\(step)"
            print("\(current):", key.serialized)
        }
        print("Final xpub:", key.neutered.serialized)
        print("Final fingerprint:", key.fingerprint.description)
    }

    struct Step: CustomStringConvertible {
        let index: Int
        let isHardened: Bool
        var description: String { isHardened ? "\(index)h" : "\(index)" }
    }

    static func parse(path: String) throws -> [Step] {
        var path = path
        if path == "m" { return [] }
        if path.hasPrefix("m/") { path = String(path.dropFirst(2)) }
        var steps = [Step]()
        for part in path.split(separator: "/") {
            var digits = Substring(part)
            let hardened = digits.last == "h" || digits.last == "'"
            if hardened { digits = digits.dropLast() }
            guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }),
                let index = Int(digits), index < (1 << 31)
            else {
                throw ValidationError("Invalid derivation path step: \(part)")
            }
            steps.append(Step(index: index, isHardened: hardened))
        }
        return steps
    }
}
