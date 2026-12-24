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
    /// A key expression that isn't valid (BIP380, BIP389), or a key of a kind its place doesn't accept: x-only keys
    /// only in `tr()` and `rawtr()`, uncompressed keys only outside segwit.
    case invalidKey
    /// Multipath tuples of different lengths (BIP389).
    case mismatchedMultipath
    /// Hardened derivation steps after an extended public key: deriving them needs the private key.
    case hardenedDerivationNeedsPrivateKey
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
            guard checksum.count == 8, Self.checksum(String(body)) == String(checksum) else { throw .invalidChecksum }
        } else if Self.checksum(descriptor) == nil {
            throw .invalidCharacter
        }
        guard let (name, args) = Self.call(body) else { throw .invalidSyntax }
        func key(_ placement: DescriptorKey.Placement) throws(DescriptorError) -> DescriptorKey {
            guard args.count == 1 else { throw .invalidSyntax }
            return try DescriptorKey(parsing: args[0], placement: placement)
        }
        switch name {
        case "pk": self = .pk(try key(.legacy))
        case "pkh": self = .pkh(try key(.legacy))
        case "wpkh": self = .wpkh(try key(.segwit))
        case "multi":
            guard args.count >= 2, let k = Int(args[0]), k >= 1, k <= args.count - 1, args.count - 1 <= 20 else {
                throw .invalidSyntax
            }
            var keys = [DescriptorKey]()
            for arg in args.dropFirst() { keys.append(try DescriptorKey(parsing: arg, placement: .legacy)) }
            self = .multisig(required: k, keys: keys)
        case "addr":
            guard args.count == 1 else { throw .invalidSyntax }
            guard Address(String(args[0])) != nil else { throw .invalidAddress }
            self = .addr(String(args[0]))
        case "raw":
            guard args.count == 1, let script = Self.bytes(args[0]) else { throw .invalidSyntax }
            self = .raw(script)
        case "rawtr": self = .rawtr(try key(.taproot))
        case "wsh":
            guard args.count == 1 else { throw .invalidSyntax }
            self = .wsh(try DescriptorMiniscript(parsing: args[0], context: .p2wsh))
        case "tr":
            guard args.count == 1 || args.count == 2 else { throw .invalidSyntax }
            let internalKey = try DescriptorKey(parsing: args[0], placement: .taproot)
            self = .tr(internalKey: internalKey, tree: args.count == 2 ? try Self.tree(args[1]) : nil)
        default:
            throw .invalidSyntax
        }
        guard Set(keys.compactMap(\.multipathCount)).count <= 1 else { throw .mismatchedMultipath }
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

    /// `TREE`: a Tapscript Miniscript expression, or `{TREE,TREE}`.
    private static func tree(_ text: Substring, depth: Int = 0) throws(DescriptorError) -> TapTree {
        guard text.first == "{" else { return .leaf(try DescriptorMiniscript(parsing: text, context: .tapscript)) }
        guard depth < 128 else { throw .treeTooDeep }
        guard text.last == "}", let parts = split(text.dropFirst().dropLast()), parts.count == 2 else {
            throw .invalidSyntax
        }
        return .branch(try tree(parts[0], depth: depth + 1), try tree(parts[1], depth: depth + 1))
    }
}
