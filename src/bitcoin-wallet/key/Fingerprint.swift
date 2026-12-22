import BitcoinCrypto

import struct BinaryParsing.ParserSpan
import struct BinaryParsing.ParsingError

/// The fingerprint of a BIP32 key: the first 4 bytes of the HASH160 of its public key.
///
/// A fingerprint identifies a key without revealing it. An extended key records its parent's fingerprint, and a key
/// origin, as in a descriptor's `[d34db33f/84h/0h/0h]` or a PSBT's derivation paths, starts at the fingerprint of the
/// master key. Its text form is the 4 bytes in hexadecimal, in order:
///
/// ```swift
/// let fingerprint = Fingerprint("d34db33f")!
/// print(fingerprint)  // d34db33f
/// print(master.fingerprint == fingerprint)
/// ```
public struct Fingerprint: Hashable, Sendable, LosslessStringConvertible {
    /// The 4 bytes, read as a big-endian integer, so that its hexadecimal digits are the text form's.
    private let value: UInt32

    private init(value: UInt32) {
        self.value = value
    }

    /// The fingerprint of a master key's parent, which it has none of: 4 zero bytes.
    public static let zero = Fingerprint(value: 0)

    /// Creates a fingerprint from its 4 bytes, or returns `nil` for any other number of bytes.
    public init?(_ bytes: [UInt8]) {
        guard bytes.count == 4 else { return nil }
        value = bytes.reduce(0) { $0 << 8 | UInt32($1) }
    }

    /// Creates a fingerprint from its text form, 8 hexadecimal digits, or returns `nil` if it isn't one.
    public init?(_ description: String) {
        guard description.count == 8, let bytes = [UInt8](hex: description) else { return nil }
        self.init(bytes)
    }

    /// The fingerprint of a public key: the first 4 bytes of its HASH160.
    init(_ publicKey: PublicKey) {
        self.init(Array(publicKey.id.prefix(4)))!
    }

    /// The fingerprint's 4 bytes, in order.
    public var bytes: [UInt8] {
        (0..<4).map { UInt8(truncatingIfNeeded: value >> (24 - 8 * $0)) }
    }

    /// The fingerprint's 4 bytes in hexadecimal, as `d34db33f`.
    public var description: String { bytes.hex }
}

// MARK: Encoding

extension Fingerprint {
    /// Reads the 4 bytes of a fingerprint, in order, as BIP32 and BIP174 serialize it.
    init(parsing input: inout ParserSpan) throws(ParsingError) {
        value = try UInt32(parsingBigEndian: &input)
    }

    /// Appends the fingerprint's 4 bytes, in order.
    func encode(into out: inout OutputRawSpan) {
        out.append(value, as: UInt32.self, .bigEndian)
    }
}
