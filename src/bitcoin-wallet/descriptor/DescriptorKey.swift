public import BitcoinCrypto

/// A key expression of a descriptor ([BIP380](https://github.com/bitcoin/bips/blob/master/bip-0380.mediawiki)): a
/// key, optionally with the origin it was derived from, and for an extended key the derivation steps to take after
/// it. The steps may end with a wildcard, `/*` or `/*h`, for every child of the key, and may include a single
/// `/<NUM;NUM;…>` tuple ([BIP389](https://github.com/bitcoin/bips/blob/master/bip-0389.mediawiki)), which makes one
/// key of each value, such as `/<0;1>` for receiving and change addresses.
///
/// ```swift
/// let key = try DescriptorKey("[d34db33f/48h/0h/0h/2h]xpub…/<0;1>/*")
/// key.isRanged // true
/// key.singlePathKeys[1].derived(at: 7).publicKey // the change key at index 7
/// ```
public struct DescriptorKey: Hashable, Sendable, CustomStringConvertible {
    /// The key of a key expression.
    public enum Key: Hashable, Sendable {
        /// A hex public key, as written: compressed, uncompressed or (in `tr()`) x-only.
        case publicKey([UInt8])
        /// A private key in WIF, which also says whether its public key is compressed.
        case secretKey(SecretKey.WIF)
        /// A BIP32 extended public or private key (`xpub`, `xprv`, `tpub`, `tprv`).
        case extended(ExtendedKey)
    }

    /// The last step of the derivation of an extended key.
    public enum Wildcard: Hashable, Sendable {
        /// The key is the one the steps lead to.
        case none
        /// `/*`: every unhardened child.
        case unhardened
        /// `/*h`: every hardened child.
        case hardened
    }

    /// Where a key expression may appear, which decides the hex keys it accepts.
    package enum Placement: Sendable {
        /// `pk()`, `pkh()` and `multi()` outside segwit: compressed or uncompressed keys.
        case legacy
        /// `wpkh()` and `wsh()`: compressed keys only.
        case segwit
        /// `tr()` and `rawtr()`: x-only or compressed keys.
        case taproot
    }

    /// The fingerprint of the key the derivation starts from and the steps from it to ``key``: `[d34db33f/48h/0h]`.
    public let origin: DerivationPath?
    /// The key: hex, WIF or extended.
    public let key: Key
    /// The derivation steps after an extended key, with the hardened bit (2³¹) set on hardened steps; a step with
    /// more than one value is a multipath tuple. The raw steps span the full `UInt32` range, so they're stored in
    /// 32 bits whatever the platform's `Int` width.
    let steps: [[UInt32]]
    /// Whether the derivation ends with a wildcard, and of which kind.
    public let wildcard: Wildcard
    /// Whether hardened steps are written `'` rather than `h`.
    let apostrophe: Bool

    /// The hardened bit (2³¹) of a raw step. A `UInt32` constant: `1 << 31` as an `Int` doesn't fit the 32-bit
    /// `Int` of platforms such as wasm32.
    private static let hardenedBit: UInt32 = 0x8000_0000

    /// Whether `index` is a valid unhardened step index (`0 ≤ index < 2³¹`), checked through `UInt32` so the
    /// bound holds on 32-bit platforms too.
    private static func isUnhardened(_ index: Int) -> Bool {
        guard let raw = UInt32(exactly: index) else { return false }
        return raw < hardenedBit
    }

    init(
        origin: DerivationPath?, key: Key, steps: [[UInt32]] = [], wildcard: Wildcard = .none, apostrophe: Bool = false
    ) {
        self.origin = origin
        self.key = key
        self.steps = steps
        self.wildcard = wildcard
        self.apostrophe = apostrophe
    }

    /// A hex public key without origin.
    public init(_ key: PublicKey) {
        self.init(origin: nil, key: .publicKey(key.data))
    }

    /// Parses a key expression, as it may appear anywhere: x-only keys are accepted, as in `tr()`.
    public init(_ text: some StringProtocol) throws(DescriptorError) {
        try self.init(parsing: Substring(text), placement: nil)
    }

    /// Parses a key expression where `placement` allows it; `nil` accepts every hex key.
    package init(parsing text: Substring, placement: Placement?) throws(DescriptorError) {
        apostrophe = text.contains("'")
        var rest = text
        if rest.first == "[" {
            guard let close = rest.firstIndex(of: "]") else { throw .invalidKey }
            origin = try Self.origin(rest[rest.index(after: rest.startIndex)..<close])
            rest = rest[rest.index(after: close)...]
        } else {
            origin = nil
        }
        guard !rest.isEmpty, !rest.contains("["), !rest.contains("]") else { throw .invalidKey }
        let parts = rest.split(separator: "/", omittingEmptySubsequences: false)
        let encoded = String(parts[0])
        if let data = [UInt8](hex: encoded), encoded.count.isMultiple(of: 2) {
            guard parts.count == 1, Self.accepts(data, placement) else { throw .invalidKey }
            key = .publicKey(data)
            steps = []
            wildcard = .none
            return
        }
        if let wif = SecretKey.WIF(encoded) {
            guard parts.count == 1, wif.isCompressed || placement == .legacy || placement == nil else {
                throw .invalidKey
            }
            key = .secretKey(wif)
            steps = []
            wildcard = .none
            return
        }
        guard let extended = try? ExtendedKey(encoded) else { throw .invalidKey }
        key = .extended(extended)
        var steps = [[UInt32]]()
        var wildcard = Wildcard.none
        for (i, part) in parts.dropFirst().enumerated() {
            let isLast = i == parts.count - 2
            if isLast, let star = Self.wildcard(part) {
                wildcard = star
            } else if part.first == "<", part.last == ">" {
                // One tuple per key, of distinct values.
                guard !steps.contains(where: { $0.count > 1 }) else { throw .invalidKey }
                let values = part.dropFirst().dropLast().split(separator: ";", omittingEmptySubsequences: false)
                var tuple = [UInt32]()
                for value in values { tuple.append(try Self.step(value)) }
                guard tuple.count >= 2, Set(tuple).count == tuple.count else { throw .invalidKey }
                steps.append(tuple)
            } else {
                steps.append([try Self.step(part)])
            }
        }
        self.steps = steps
        self.wildcard = wildcard
    }

    private static func accepts(_ data: [UInt8], _ placement: Placement?) -> Bool {
        switch data.count {
        case PublicKey.compressedLength: PublicKey(compressed: data) != nil
        case PublicKey.uncompressedLength:
            (placement == .legacy || placement == nil) && data.first == 4 && PublicKey(uncompressed: data) != nil
        case PublicKey.xOnlyLength: (placement == .taproot || placement == nil) && PublicKey(xOnly: data) != nil
        default: false
        }
    }

    /// `d34db33f/48h/0h`.
    private static func origin(_ text: Substring) throws(DescriptorError) -> DerivationPath {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard let fingerprint = Fingerprint(String(parts[0])) else { throw .invalidKey }
        var indices = [UInt32]()
        for part in parts.dropFirst() { indices.append(try step(part)) }
        return DerivationPath(
            fingerprint: fingerprint, indices: indices)
    }

    /// `NUM`, `NUMh` or `NUM'`, below 2³¹.
    private static func step(_ text: Substring) throws(DescriptorError) -> UInt32 {
        var digits = text
        var hardened = false
        if let last = digits.last, last == "h" || last == "'" {
            digits = digits.dropLast()
            hardened = true
        }
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber),
            let n = UInt32(digits), n < hardenedBit
        else { throw .invalidKey }
        return hardened ? n | hardenedBit : n
    }

    private static func wildcard(_ text: Substring) -> Wildcard? {
        switch text {
        case "*": .unhardened
        case "*h", "*'": .hardened
        default: nil
        }
    }

    // MARK: Text

    /// The key expression, as a descriptor writes it.
    public var description: String {
        var text = ""
        if let origin {
            text += "[\(origin.fingerprint)"
            for index in origin.indices { text += "/" + step(index) }
            text += "]"
        }
        switch key {
        case .publicKey(let data): text += data.hex
        case .secretKey(let wif): text += wif.serialized
        case .extended(let extended): text += extended.serialized
        }
        for step in steps {
            text +=
                "/" + (step.count == 1 ? self.step(step[0]) : "<" + step.map(self.step).joined(separator: ";") + ">")
        }
        switch wildcard {
        case .none: break
        case .unhardened: text += "/*"
        case .hardened: text += "/*" + (apostrophe ? "'" : "h")
        }
        return text
    }

    private func step(_ index: UInt32) -> String {
        index & Self.hardenedBit == 0 ? "\(index)" : "\(index & ~Self.hardenedBit)" + (apostrophe ? "'" : "h")
    }

    // MARK: Derivation

    /// Whether the key ends with a wildcard, so that it stands for a key at every index.
    public var isRanged: Bool { wildcard != .none }

    /// Whether the derivation has a `/<NUM;NUM;…>` tuple.
    public var isMultipath: Bool { multipathCount != nil }

    /// The number of values of the tuple, if there is one.
    public var multipathCount: Int? { steps.first { $0.count > 1 }?.count }

    /// One key for each value of the tuple, in order; the key itself when there is none.
    public var singlePathKeys: [DescriptorKey] {
        guard let count = multipathCount else { return [self] }
        return (0..<count).map { i in
            DescriptorKey(
                origin: origin, key: key, steps: steps.map { $0.count > 1 ? [$0[i]] : $0 }, wildcard: wildcard,
                apostrophe: apostrophe)
        }
    }

    /// The key at `index` of a ranged key, with the index as its last step; the key itself when it isn't ranged.
    ///
    /// - Precondition: The key has a single path, and `index` is below 2³¹.
    public func derived(at index: Int) -> DescriptorKey {
        precondition(!isMultipath, "Use singlePathKeys to choose a path first")
        precondition(Self.isUnhardened(index))
        guard isRanged else { return self }
        let rawIndex = UInt32(index) // Safe: validated unhardened above.
        let step = wildcard == .hardened ? rawIndex | Self.hardenedBit : rawIndex
        return DescriptorKey(origin: origin, key: key, steps: steps + [[step]], apostrophe: apostrophe)
    }

    /// The derivation steps after the key, for a single-path key that isn't ranged.
    private var path: [UInt32]? {
        guard !isRanged, !isMultipath else { return nil }
        return steps.map { $0[0] }
    }

    /// The extended key the derivation leads to.
    private func derivedExtendedKey() throws(DescriptorError) -> ExtendedKey? {
        guard case .extended(let extended) = key, let path else { return nil }
        guard extended.isPrivate || path.allSatisfy({ $0 & Self.hardenedBit == 0 }) else {
            throw .hardenedDerivationNeedsPrivateKey
        }
        // An invalid child, with a probability below 1 in 2¹²⁷, stands for no key.
        return try? extended.derived(
            DerivationPath(
                fingerprint: .zero, indices: path))
    }

    /// The key a single-path key that isn't ranged stands for; `nil` for a ranged or multipath key, and in the
    /// extremely unlikely case that a derivation step gives an invalid key (BIP32).
    ///
    /// - Throws: `hardenedDerivationNeedsPrivateKey` for hardened steps after an extended public key.
    public func resolved() throws(DescriptorError) -> PublicKey? {
        guard path != nil else { return nil }
        switch key {
        case .publicKey(let data):
            return data.count == PublicKey.xOnlyLength ? PublicKey(xOnly: data) : PublicKey(data)
        case .secretKey(let wif):
            let key = PublicKey(wif.secretKey)
            return wif.isCompressed ? key : key.uncompressedData.flatMap { PublicKey(uncompressed: $0) }
        case .extended:
            guard let derived = try derivedExtendedKey() else { return nil }
            return derived.publicKey
        }
    }

    /// The private key a single-path key that isn't ranged stands for, when it has one.
    public var secretKey: SecretKey? {
        switch key {
        case .publicKey: nil
        case .secretKey(let wif): path != nil ? wif.secretKey : nil
        case .extended: (try? derivedExtendedKey())??.secretKey
        }
    }

    /// The BIP32 origin of the key a single-path key that isn't ranged stands for, as PSBTs record it: the
    /// fingerprint of the key the derivation starts from, and every step from it. Without an origin, the derivation
    /// starts at the key itself.
    public var keySource: DerivationPath? {
        guard let path else { return nil }
        let fingerprint: Fingerprint
        var indices: [UInt32]
        if let origin {
            fingerprint = origin.fingerprint
            indices = origin.indices
        } else {
            switch key {
            case .extended(let extended): fingerprint = extended.fingerprint
            default:
                guard let key = try? resolved() else { return nil }
                fingerprint = key.fingerprint
            }
            indices = []
        }
        indices += path
        return DerivationPath(
            fingerprint: fingerprint, indices: indices)
    }
}
