import BitcoinBase
import BitcoinCrypto
import BitcoinMiniscript
public import BitcoinMiniscriptCore

/// Why a descriptor string could not be parsed.
public enum DescriptorError: Error, Equatable, Sendable {
    /// The checksum after `#` is malformed or doesn't match the descriptor.
    case invalidChecksum
    /// A character outside the descriptor character set.
    case invalidCharacter
    /// Not a supported descriptor, or arguments that don't fit it.
    case invalidSyntax
    /// A key that isn't a valid hex public key of the kind the context needs: compressed or x-only in `tr()`,
    /// compressed or uncompressed elsewhere, compressed under `wsh()`.
    case invalidKey
    /// An address `addr()` doesn't recognize.
    case invalidAddress
    /// The Miniscript expression under `wsh()` or in a `tr()` leaf.
    case invalidMiniscript(ParseError)
    /// A `tr()` script tree deeper than the 128 levels taproot allows.
    case treeTooDeep
}

extension Descriptor {
    /// Parses a descriptor, with or without its `#` checksum, which must match when present (BIP380).
    public init(parsing descriptor: String) throws(DescriptorError) {
        var body = Substring(descriptor)
        if let hash = descriptor.firstIndex(of: "#") {
            body = descriptor[..<hash]
            let checksum = descriptor[descriptor.index(after: hash)...]
            guard checksum.count == 8, Self.checksum(String(body)) == checksum else { throw .invalidChecksum }
        } else if Self.checksum(descriptor).isEmpty {
            throw .invalidCharacter
        }
        guard let (name, args) = Self.call(body) else { throw .invalidSyntax }
        switch name {
        case "pk":
            guard args.count == 1, let key = Self.bytes(args[0]), PublicKey(key) != nil else { throw .invalidKey }
            self = .pk(key)
        case "multi":
            guard args.count >= 2, let k = Int(args[0]), k >= 1, k <= args.count - 1, args.count - 1 <= 20 else {
                throw .invalidSyntax
            }
            var keys = [[UInt8]]()
            for arg in args.dropFirst() {
                guard let key = Self.bytes(arg), PublicKey(key) != nil else { throw .invalidKey }
                keys.append(key)
            }
            self = .multisig(required: k, keys: keys)
        case "addr":
            guard args.count == 1 else { throw .invalidSyntax }
            guard Address(String(args[0])) != nil else { throw .invalidAddress }
            self = .addr(String(args[0]))
        case "raw":
            guard args.count == 1, let script = Self.bytes(args[0]) else { throw .invalidSyntax }
            self = .raw(script)
        case "rawtr":
            guard args.count == 1, let key = Self.bytes(args[0]), key.count == 32, PublicKey(xOnly: key) != nil else {
                throw .invalidKey
            }
            self = .rawtr(key)
        case "wsh":
            guard args.count == 1 else { throw .invalidSyntax }
            self = .wsh(try Self.miniscript(args[0], .p2wsh))
        case "tr":
            guard args.count == 1 || args.count == 2 else { throw .invalidSyntax }
            let internalKey = try Self.xOnlyKey(args[0])
            self = .tr(internalKey: internalKey, tree: args.count == 2 ? try Self.tree(args[1]) : nil)
        default:
            throw .invalidSyntax
        }
    }

    /// `name(arg1,arg2,…)`, split at the commas that aren't nested in parentheses or braces.
    private static func call(_ text: Substring) -> (name: Substring, args: [Substring])? {
        guard let open = text.firstIndex(of: "("), text.last == ")" else { return nil }
        let inner = text[text.index(after: open)..<text.index(before: text.endIndex)]
        guard let args = split(inner) else { return nil }
        return (text[..<open], args)
    }

    /// Splits at the top-level commas; `nil` if brackets don't balance.
    private static func split(_ text: Substring) -> [Substring]? {
        var args = [Substring]()
        var depth = 0
        var start = text.startIndex
        for i in text.indices {
            switch text[i] {
            case "(", "{": depth += 1
            case ")", "}":
                depth -= 1
                if depth < 0 { return nil }
            case "," where depth == 0:
                args.append(text[start..<i])
                start = text.index(after: i)
            default: break
            }
        }
        guard depth == 0 else { return nil }
        args.append(text[start...])
        return args
    }

    private static func bytes(_ hex: Substring) -> [UInt8]? {
        guard hex.count.isMultiple(of: 2), !hex.isEmpty else { return nil }
        return [UInt8](hex: String(hex))
    }

    /// An x-only key, or a compressed key converted to x-only (BIP386).
    private static func xOnlyKey(_ hex: Substring) throws(DescriptorError) -> PublicKey {
        guard let data = bytes(hex) else { throw .invalidKey }
        if data.count == 32, let key = PublicKey(xOnly: data) { return key }
        if data.count == 33, let key = PublicKey(compressed: data), let xOnly = PublicKey(xOnly: [UInt8](key.xOnlyData)) {
            return xOnly
        }
        throw .invalidKey
    }

    private static func miniscript(_ source: Substring, _ context: Miniscript.Context) throws(DescriptorError)
        -> Miniscript
    {
        do throws(ParseError) {
            return try Miniscript(String(source), context: context)
        } catch {
            throw .invalidMiniscript(error)
        }
    }

    /// `TREE`: a Tapscript Miniscript expression, or `{TREE,TREE}`.
    private static func tree(_ text: Substring, depth: Int = 0) throws(DescriptorError) -> TapTree {
        guard text.first == "{" else { return .leaf(try miniscript(text, .tapscript)) }
        guard depth < 128 else { throw .treeTooDeep }
        guard text.last == "}", let parts = split(text.dropFirst().dropLast()), parts.count == 2 else {
            throw .invalidSyntax
        }
        return .branch(try tree(parts[0], depth: depth + 1), try tree(parts[1], depth: depth + 1))
    }
}
