import Foundation

package import struct BinaryParsing.ParserSpan
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter

/// A BIP32 key origin: the fingerprint of the key a derivation starts from, and its steps.
///
/// Descriptors write it in brackets before a key, as in `[d34db33f/84h/0h/0h]xpub…`, and PSBTs record it for each
/// key they need signatures from. Its text form is the fingerprint followed by the steps:
///
/// ```swift
/// let path = DerivationPath(fingerprint: master.fingerprint, steps: [.hardened(84), .hardened(0), .hardened(0), 0, 5])
/// print(path)  // d34db33f/84h/0h/0h/0/5
/// DerivationPath("d34db33f/84h/0h/0h/0/5") == path  // true
/// ```
public struct DerivationPath: Hashable, Sendable, LosslessStringConvertible {
    /// A step of a derivation: a child index, hardened or not.
    public struct Step: Hashable, Sendable, ExpressibleByIntegerLiteral, CustomStringConvertible {
        /// The child index, without the hardened bit. Below 2³¹, so it fits any platform's `Int`.
        public let index: Int

        /// Whether the step derives the hardened child.
        public let isHardened: Bool

        /// Creates a step.
        ///
        /// - Precondition: `0 ≤ index < 2³¹`.
        public init(_ index: Int, hardened: Bool = false) {
            precondition(DerivationPath.isUnhardened(index))
            self.index = index
            isHardened = hardened
        }

        /// The hardened step at `index`.
        ///
        /// - Precondition: `0 ≤ index < 2³¹`.
        public static func hardened(_ index: Int) -> Self { Self(index, hardened: true) }

        /// An unhardened step, as in `[.hardened(84), 0, 5]`.
        public init(integerLiteral index: Int) { self.init(index) }

        /// The step with the hardened bit (2³¹) set when it's hardened, as BIP32 serializes it: the full `UInt32`
        /// range, stored in 32 bits whatever the platform's `Int` width.
        init(rawValue: UInt32) {
            self.init(Int(rawValue & ~DerivationPath.hardenedBit), hardened: rawValue & DerivationPath.hardenedBit != 0)
        }

        /// The step with the hardened bit (2³¹) set when it's hardened, as BIP32 serializes it.
        var rawValue: UInt32 { isHardened ? UInt32(index) | DerivationPath.hardenedBit : UInt32(index) }

        /// The index, followed by `h` when hardened: `84h`.
        public var description: String { isHardened ? "\(index)h" : "\(index)" }
    }

    /// The hardened bit (2³¹) of a raw index. A `UInt32` constant: `1 << 31` as an `Int` doesn't fit the 32-bit
    /// `Int` of platforms such as wasm32.
    static let hardenedBit: UInt32 = 0x8000_0000

    /// Whether `index` is a valid unhardened child index (`0 ≤ index < 2³¹`), checked through `UInt32` so the
    /// bound holds on 32-bit platforms too.
    static func isUnhardened(_ index: Int) -> Bool {
        guard let raw = UInt32(exactly: index) else { return false }
        return raw < hardenedBit
    }

    /// Creates a key origin from the fingerprint of the key the derivation starts from, and its steps.
    public init(fingerprint: Fingerprint, steps: [Step] = []) {
        self.fingerprint = fingerprint
        indices = steps.map(\.rawValue)
    }

    /// Creates a key origin from steps with the hardened bit (2³¹) set on hardened ones.
    package init(fingerprint: Fingerprint, indices: [UInt32]) {
        self.fingerprint = fingerprint
        self.indices = indices
    }

    /// Parses the text form, `d34db33f/84h/0h/0h`: the fingerprint in hexadecimal, then each step, hardened ones
    /// followed by `h` or `'`. Returns `nil` if the text isn't one.
    public init?(_ description: String) {
        let parts = description.split(separator: "/", omittingEmptySubsequences: false)
        guard let fingerprint = Fingerprint(String(parts[0])) else { return nil }
        var steps = [Step]()
        for part in parts.dropFirst() {
            var digits = part
            let hardened = digits.last == "h" || digits.last == "'"
            if hardened { digits = digits.dropLast() }
            guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }), let index = UInt32(digits),
                index < Self.hardenedBit
            else { return nil }
            steps.append(Step(Int(index), hardened: hardened))
        }
        self.init(fingerprint: fingerprint, steps: steps)
    }

    /// The fingerprint of the key the derivation starts from, usually a master key.
    public let fingerprint: Fingerprint

    /// The steps, with the hardened bit (2³¹) set on hardened ones, as BIP32 and BIP174 serialize them: the full
    /// `UInt32` range, stored in 32 bits whatever the platform's `Int` width.
    package let indices: [UInt32]

    /// The steps from the key with ``fingerprint`` to the derived key.
    public var steps: [Step] { indices.map(Step.init(rawValue:)) }

    /// The fingerprint followed by each step, as in `d34db33f/84h/0h/0h`.
    public var description: String {
        ([fingerprint.description] + steps.map(\.description)).joined(separator: "/")
    }
}

extension DerivationPath: BinaryCodable {
    package enum DecodingError: Error {
        case invalidFingerprint, invalidIndex
    }

    package init(parsing input: inout ParserSpan, format: Never?) throws(DecodingError) {
        guard let fingerprint = try? Fingerprint(parsing: &input) else {
            throw .invalidFingerprint
        }
        self.fingerprint = fingerprint
        var indicesRaw = [UInt32]()
        while !input.isEmpty {
            let indexElement: UInt32
            do {
                indexElement = try .init(parsingLittleEndian: &input)
            } catch {
                throw .invalidIndex
            }
            indicesRaw.append(indexElement)
        }
        indices = indicesRaw
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
        counter.countSize(MemoryLayout<UInt32>.size * indices.count)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        fingerprint.encode(into: &out)
        for i in indices {
            out.append(i, as: UInt32.self, .littleEndian)
        }
    }
}
