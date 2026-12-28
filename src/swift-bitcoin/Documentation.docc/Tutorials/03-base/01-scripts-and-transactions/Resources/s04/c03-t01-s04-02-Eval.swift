import ArgumentParser
import BitcoinBase
import BitcoinCrypto

struct Eval: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Run a script on an initial stack using the Bitcoin script interpreter."
    )

    @Argument(help: "Script bytes in hexadecimal.")
    var hex: String

    @Option(name: .long, help: "Initial stack item in hexadecimal (repeat for multiple items, bottom first).")
    var stack: [String] = []

    func run() throws {
        guard let bytes = try? Base16.decode(hex) else {
            throw ValidationError("Invalid script hexadecimal string.")
        }
        var initialStack = [[UInt8]]()
        for itemHex in stack {
            guard let item = try? Base16.decode(itemHex) else {
                throw ValidationError("Invalid stack item hexadecimal string: \(itemHex)")
            }
            initialStack.append(item)
        }

        let script = Script(bytes)
        do {
            let result = try script.run(.standard, stack: initialStack)
            print("Stack depth: \(result.count)")
            for (index, item) in result.enumerated() {
                let number = try? ScriptNumber(item)
                let numberText = number.map { " (number: \($0.value))" } ?? ""
                print("  [\(index)]: \(item.isEmpty ? "<empty>" : Base16.encode(item))\(numberText)")
            }
            if let top = result.last {
                print("Top is truthy: \(castToBool(top))")
            }
        } catch {
            print("Script failed: \(error)")
            throw ExitCode.failure
        }
    }

    private func castToBool(_ data: [UInt8]) -> Bool {
        for (index, byte) in data.enumerated() where byte != 0 {
            return !(index == data.count - 1 && byte == 0x80)
        }
        return false
    }
}
