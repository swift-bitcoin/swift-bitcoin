import BitcoinCrypto
public import BitcoinMiniscript
public import BitcoinMiniscriptCore

/// The Miniscript expression of a `wsh()` descriptor or a `tr()` leaf, whose keys are key expressions
/// (``DescriptorKey``), such as `and_v(v:pk([d34db33f/48h/0h/0h/2h]xpub…/0/*),older(144))`.
///
/// It is type-checked when parsed. Once each of its keys stands for a single public key (for a ranged key, after
/// ``Descriptor/derived(at:)``), it compiles to ``miniscript``, with those keys in hex.
public struct DescriptorMiniscript: Equatable, Sendable, CustomStringConvertible {
    /// The script context: P2WSH under `wsh()`, Tapscript in a `tr()` leaf.
    public let context: Miniscript.Context
    /// The expression's type and properties, checked when it was parsed.
    public let properties: MiniscriptProperties
    /// The key expressions, in the order they first appear.
    public let keys: [DescriptorKey]
    /// The expression in its canonical form, with its key expressions as written.
    public let description: String
    /// The expression with its keys in hex; `nil` while some key is ranged or multipath, or can't be derived.
    public let miniscript: Miniscript?

    /// Whether two expressions are the same text in the same context.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.context == rhs.context && lhs.description == rhs.description
    }

    package init(parsing text: Substring, context: Miniscript.Context) throws(DescriptorError) {
        let root: ASTNode?
        do throws(ParseError) {
            root = try ASTNode(String(text))
        } catch {
            throw .invalidMiniscript(error)
        }
        guard let root else { throw .invalidMiniscript(.emptyExpression) }
        let desugared = root.desugared
        (consume root).tearDown()
        self = try Self.checking(desugared, context)
    }

    /// Type-checks a desugared expression, then releases it.
    private static func checking(_ desugared: consuming ASTNode, _ context: Miniscript.Context) throws(DescriptorError)
        -> Self
    {
        let result: Result<Self, DescriptorError>
        do throws(DescriptorError) {
            result = .success(try Self(copy desugared, context))
        } catch {
            result = .failure(error)
        }
        // Not in a `defer`: a `consume` there leaves the local to be released recursively.
        (consume desugared).tearDown()
        return try result.get()
    }

    private init(_ desugared: ASTNode, _ context: Miniscript.Context) throws(DescriptorError) {
        if desugared.containsRawKeyHash { throw .invalidMiniscript(.rawKeyHashNotAllowed) }
        let properties: MiniscriptProperties
        do throws(ParseError) {
            properties = try desugared.properties(in: context)
        } catch {
            throw .invalidMiniscript(error)
        }
        guard properties.type == .B else { throw .invalidMiniscript(.invalidTopLevelType) }
        var keys = [DescriptorKey]()
        var parsed = [String: DescriptorKey]()
        for text in desugared.keys where parsed[text] == nil {
            let key = try DescriptorKey(parsing: Substring(text), placement: context == .tapscript ? .taproot : .segwit)
            parsed[text] = key
            keys.append(key)
        }
        self.context = context
        self.properties = properties
        self.keys = keys
        // Keys as ``DescriptorKey`` prints them, which ``mappingKeys(_:)`` relies on.
        let normalized = desugared.mappingKeys { parsed[$0]?.description ?? $0 }
        let sugared = normalized.resugared
        (consume normalized).tearDown()
        description = sugared.description
        (consume sugared).tearDown()

        // Compiles with the keys in hex, when each stands for one key.
        var hex = [String: String]()
        for (text, key) in parsed {
            guard let publicKey = try? key.resolved() else { break }
            hex[text] = Self.encoded(publicKey, context)
        }
        guard hex.count == parsed.count else {
            miniscript = nil
            return
        }
        let compiled = desugared.mappingKeys { hex[$0] ?? $0 }
        do throws(ParseError) {
            miniscript = try Miniscript(desugared: compiled, context: context)
        } catch {
            throw .invalidMiniscript(error)
        }
    }

    private static func encoded(_ key: PublicKey, _ context: Miniscript.Context) -> String {
        switch context {
        case .p2wsh: key.compressedData?.hex ?? key.data.hex
        case .tapscript: key.xOnlyData.hex
        }
    }

    /// The expression with every key replaced by `transform`'s result.
    func mappingKeys(_ transform: (DescriptorKey) -> DescriptorKey) throws(DescriptorError) -> DescriptorMiniscript {
        // The canonical text parses back.
        let root = try! ASTNode(description)!
        var replacements = [String: String]()
        for key in keys { replacements[key.description] = transform(key).description }
        let mapped = root.mappingKeys { replacements[$0] ?? $0 }
        (consume root).tearDown()
        let desugared = mapped.desugared
        (consume mapped).tearDown()
        return try Self.checking(desugared, context)
    }
}
