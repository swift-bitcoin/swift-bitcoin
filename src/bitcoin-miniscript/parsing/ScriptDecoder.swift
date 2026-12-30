public import BitcoinBase
public import BitcoinCrypto
import BitcoinMiniscriptCore
import Crypto

/// Decoding a script back into a Miniscript expression.
///
/// The decoder reads the script from its end, since most fragments are recognized by their last operation
/// (`CHECKSIG`, `BOOLAND`, `ENDIF`…). It is lenient about encodings: ``Miniscript/init(decoding:context:keys:allowRawKeyHashes:)``
/// compiles the result again and requires the same script, which rejects non-minimal pushes, `CHECKSIG VERIFY`
/// where `CHECKSIGVERIFY` belongs, and any other non-canonical encoding.
///
/// Where several expressions compile to the same script, it decodes the one with `and_v` outermost: `[X] [Y] [Z]` is
/// `and_v(X,and_v(Y,Z))`, and `c:`, `v:`, `n:`, `and_b` and the like apply to a single expression, never to an
/// `and_v` chain. Those choices are always well-typed when an alternative is.
///
/// Like everything over expression trees here, it uses explicit stacks rather than recursion.
struct ScriptDecoder {
    init(_ ops: [Script.Operation], context: Miniscript.Context, keys: [PublicKey], allowRawKeyHashes: Bool) {
        // Split the VERIFY forms, so `v:` is decoded the same way after every fragment.
        self.ops = ops.flatMap { op -> [Script.Operation] in
            switch op {
            case .checkSigVerify: [.checkSig, .verify]
            case .checkMultisigVerify: [.checkMultisig, .verify]
            case .equalVerify: [.equal, .verify]
            case .numEqualVerify: [.numEqual, .verify]
            default: [op]
            }
        }
        self.context = context
        self.keys = keys
        self.allowRawKeyHashes = allowRawKeyHashes
        position = self.ops.count
    }

    private let ops: [Script.Operation]
    private let context: Miniscript.Context
    /// Candidates for the keys of `pk_h`, of which the script only has the hash.
    private let keys: [PublicKey]
    /// Whether a `pk_h` of an unknown key decodes as `expr_raw_pk_h`.
    private let allowRawKeyHashes: Bool
    /// Operations before this index are still to decode.
    private var position: Int

    private enum Task {
        /// An `and_v` chain: one expression, then possibly more before it.
        case expression
        /// One expression.
        case single
        /// After an expression: if more come before it, the chain continues.
        case maybeAndV
        /// A `W` expression: `a:X` or `s:X`.
        case w
        /// The operation before must be this one.
        case expect(Script.Operation)
        /// After `<k> EQUAL` and `count` subexpressions of `thresh`.
        case thresh(k: Int, count: Int)
        /// After the branch before `ENDIF`.
        case afterEndIfBranch
        /// After the branch before `ELSE`.
        case afterElseBranch
        /// Combine the expressions just decoded.
        case make(Make)
    }

    private enum Make {
        case wrapper(String)
        case binary(String)
        case andOr
        case thresh(k: Int, count: Int)
    }

    mutating func decode() throws(ParseError) -> ASTNode {
        var built = [ASTNode]()
        do throws(ParseError) {
            try decode(&built)
            guard position == 0, built.count == 1 else { throw ParseError.invalidScript }
            return built[0]
        } catch {
            // Release partly built expressions without recursing.
            while let node = built.popLast() { (consume node).tearDown() }
            throw error
        }
    }

    private mutating func decode(_ built: inout [ASTNode]) throws(ParseError) {
        var tasks = [Task.expression]
        while let task = tasks.popLast() {
            switch task {
            case .expression:
                tasks += [.maybeAndV, .single]
            case .maybeAndV:
                guard let op = peek() else { break }
                switch op {
                // The start of a branch, or of the expression a wrapper applies to.
                case .if, .notIf, .else, .toAltStack, .swap: break
                default: tasks += [.maybeAndV, .make(.binary("and_v")), .single]
                }
            case .single:
                try single(&tasks, &built)
            case .w:
                if peek() == .fromAltStack {
                    position -= 1
                    tasks += [.make(.wrapper("a")), .expect(.toAltStack), .expression]
                } else {
                    tasks += [.make(.wrapper("s")), .expect(.swap), .expression]
                }
            case .expect(let op):
                guard try take() == op else { throw .invalidScript }
            case .thresh(let k, let count):
                if peek() == .add {
                    position -= 1
                    tasks += [.thresh(k: k, count: count + 1), .w]
                } else {
                    tasks += [.make(.thresh(k: k, count: count + 1)), .single]
                }
            case .afterEndIfBranch:
                switch try take() {
                case .else:
                    tasks += [.afterElseBranch, .expression]
                case .if:
                    // `DUP IF [X] ENDIF` or `SIZE 0NOTEQUAL IF [X] ENDIF`
                    if peek() == .dup {
                        position -= 1
                        built.append(.wrapper("d", built.removeLast()))
                    } else if peek() == .zeroNotEqual && peek(1) == .size {
                        position -= 2
                        built.append(.wrapper("j", built.removeLast()))
                    } else {
                        throw .invalidScript
                    }
                case .notIf:
                    // `[X] IFDUP NOTIF [Z] ENDIF` or `[X] NOTIF [Z] ENDIF`
                    if peek() == .ifDup {
                        position -= 1
                        tasks += [.make(.binary("or_d")), .single]
                    } else {
                        tasks += [.make(.binary("or_c")), .single]
                    }
                default:
                    throw .invalidScript
                }
            case .afterElseBranch:
                switch try take() {
                // `IF [X] ELSE [Z] ENDIF`
                case .if: try make(.binary("or_i"), &built)
                // `[X] NOTIF [Z] ELSE [Y] ENDIF`
                case .notIf: tasks += [.make(.andOr), .single]
                default: throw .invalidScript
                }
            case .make(let make):
                try self.make(make, &built)
            }
        }
    }

    /// Decodes the expression that ends here, or schedules the tasks that do.
    private mutating func single(_ tasks: inout [Task], _ built: inout [ASTNode]) throws(ParseError) {
        let op = try take()
        switch op {
        case .zero:
            built.append(.arg("0"))
        case .constant(1):
            built.append(.arg("1"))
        case .pushBytes(let data) where data.count == context.keyLength:
            built.append(.fragment("pk_k", [.arg(try key(data))]))
        case .checkSig:
            tasks += [.make(.wrapper("c")), .single]
        case .verify:
            // `DUP HASH160 <hash> EQUALVERIFY` is `pk_h`; otherwise this is `v:`.
            if peek() == .equal, case .pushBytes(let hash) = peek(1), hash.count == 20, peek(2) == .hash160,
                peek(3) == .dup
            {
                position -= 4
                if let key = key(hash: hash) {
                    built.append(.fragment("pk_h", [.arg(key)]))
                } else if allowRawKeyHashes {
                    built.append(.fragment("expr_raw_pk_h", [.arg(hash.hex)]))
                } else {
                    throw .unknownKeyHash(hash)
                }
            } else {
                tasks += [.make(.wrapper("v")), .single]
            }
        case .equal:
            // `SIZE <32> EQUALVERIFY <hash op> <hash> EQUAL`, otherwise `thresh`: `… <k> EQUAL`.
            if case .pushBytes(let hash) = peek(), let hashOp = peek(1), let (name, length) = Self.hashFragment(hashOp),
                hash.count == length, peek(2) == .verify, peek(3) == .equal, peek(4) == .pushBytes([0x20]),
                peek(5) == .size
            {
                position -= 6
                built.append(.fragment(name, [.arg(hash.hex)]))
            } else {
                tasks.append(.thresh(k: try number(take()), count: 0))
            }
        case .checkMultisig:
            // `<k> <key1> … <keyn> <n> CHECKMULTISIG`
            let n = try number(take())
            guard n >= 1, n <= position else { throw .invalidScript }
            var keys = [ASTNode]()
            for _ in 0..<n {
                guard case .pushBytes(let data) = try take() else { throw .invalidScript }
                keys.append(.arg(try key(data)))
            }
            let k = try number(take())
            built.append(.fragment("multi", [.arg(String(k))] + keys.reversed()))
        case .numEqual:
            // `<key1> CHECKSIG <key2> CHECKSIGADD … <keyn> CHECKSIGADD <k> NUMEQUAL`
            let k = try number(take())
            var keys = [ASTNode]()
            while peek() == .checkSigAdd {
                position -= 1
                guard case .pushBytes(let data) = try take() else { throw .invalidScript }
                keys.append(.arg(try key(data)))
            }
            guard try take() == .checkSig, case .pushBytes(let data) = try take() else { throw .invalidScript }
            keys.append(.arg(try key(data)))
            built.append(.fragment("multi_a", [.arg(String(k))] + keys.reversed()))
        case .checkSequenceVerify, .checkLocktimeVerify:
            let n = try number(take())
            built.append(.fragment(op == .checkSequenceVerify ? "older" : "after", [.arg(String(n))]))
        case .zeroNotEqual:
            tasks += [.make(.wrapper("n")), .single]
        case .boolAnd, .boolOr:
            // `[X] [Y] BOOLAND`: Y is decoded first.
            tasks += [.make(.binary(op == .boolAnd ? "and_b" : "or_b")), .single, .w]
        case .endIf:
            tasks += [.afterEndIfBranch, .expression]
        default:
            throw .invalidScript
        }
    }

    /// Combines the last decoded expressions, which were decoded from the end: the last one is leftmost in the script.
    private func make(_ make: Make, _ built: inout [ASTNode]) throws(ParseError) {
        func pop(_ n: Int) throws(ParseError) -> [ASTNode] {
            guard built.count >= n else { throw .invalidScript }
            return (0..<n).map { _ in built.removeLast() }
        }
        switch make {
        case .wrapper(let name):
            built.append(.wrapper(name, try pop(1)[0]))
        case .binary(let name):
            built.append(.fragment(name, try pop(2)))
        case .andOr:
            // In script order X, Z, Y.
            let xzy = try pop(3)
            built.append(.fragment("andor", [xzy[0], xzy[2], xzy[1]]))
        case .thresh(let k, let count):
            built.append(.fragment("thresh", [.arg(String(k))] + (try pop(count))))
        }
    }

    // MARK: Operations

    private func peek(_ offset: Int = 0) -> Script.Operation? {
        let index = position - 1 - offset
        return index >= 0 ? ops[index] : nil
    }

    private mutating func take() throws(ParseError) -> Script.Operation {
        guard let op = peek() else { throw .invalidScript }
        position -= 1
        return op
    }

    private func number(_ op: Script.Operation) throws(ParseError) -> Int {
        switch op {
        case .zero: return 0
        case .constant(let k): return Int(k)
        case .pushBytes(let data) where data.count <= 5:
            guard let number = try? ScriptNumber(data, extendedLength: true) else { throw .invalidScript }
            guard let value = Int(exactly: number.value) else { throw .invalidScript }
            return value
        default: throw .invalidScript
        }
    }

    /// The Miniscript argument for a key pushed by the script.
    private func key(_ data: [UInt8]) throws(ParseError) -> String {
        guard data.count == context.keyLength, context.key(data) != nil else { throw .invalidScript }
        return data.hex
    }

    /// The Miniscript argument for the key of a `pk_h`, found by its hash among the known keys.
    private func key(hash: [UInt8]) -> String? {
        keys.first { [UInt8](BitcoinCrypto::Hash160.hash(data: context.keyData($0))) == hash }.map {
            context.keyData($0).hex
        }
    }

    private static func hashFragment(_ op: Script.Operation) -> (String, Int)? {
        switch op {
        case .sha256: ("sha256", 32)
        case .hash256: ("hash256", 32)
        case .ripemd160: ("ripemd160", 20)
        case .hash160: ("hash160", 20)
        default: nil
        }
    }
}

extension Miniscript {
    /// Decodes a script into the Miniscript expression it encodes.
    ///
    /// - Parameters:
    ///   - script: A witness script (P2WSH) or leaf script (Tapscript).
    ///   - context: The script context the script is used in.
    ///   - keys: Keys the script may use in `pk_h` (or `pkh`), where it only contains their hashes.
    ///   - allowRawKeyHashes: Decode a `pk_h` whose key isn't in `keys` as `expr_raw_pkh(H)`, with the key's hash,
    ///     as rust-miniscript does. Raw key hashes aren't part of the Miniscript specification.
    /// - Throws: ``ParseError/invalidScript`` if the script isn't the canonical encoding of a valid expression of
    ///   type `B`, ``ParseError/unknownKeyHash(_:)`` for a `pk_h` key not in `keys` (unless `allowRawKeyHashes`), and
    ///   the errors of type checking.
    public init(
        decoding script: Script, context: Context = .p2wsh, keys: [PublicKey] = [], allowRawKeyHashes: Bool = false
    ) throws(ParseError) {
        guard script.unparsable.isEmpty else { throw .invalidScript }
        var decoder = ScriptDecoder(script.ops, context: context, keys: keys, allowRawKeyHashes: allowRawKeyHashes)
        try self.init(desugared: decoder.decode(), context: context)
        // Only the canonical encoding decodes.
        guard compiled == script.ops else { throw .invalidScript }
    }
}
