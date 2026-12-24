import struct BinaryParsing.ParserSpan
import struct BinaryParsing.ParsingError
package import protocol BitcoinCrypto.BinaryDecodable
package import enum BitcoinCrypto.BinaryDecodingError

/// An error from creating a value, such as a ``Transaction``, from its serialization.
public enum DeserializationError: Error, Equatable, Sendable {
    /// The bytes end before the value does.
    case unexpectedEnd

    /// A field holds a value it can't have, such as a count larger than the data that follows it.
    case invalidData

    /// Bytes are left over after the value.
    case trailingBytes
}

extension DeserializationError {
    /// The error to report for an error from parsing.
    package init(_ error: any Error) {
        switch error {
        case let error as DeserializationError: self = error
        case let error as ParsingError where error.status == .insufficientData: self = .unexpectedEnd
        case BinaryDecodingError.outOfRange: self = .unexpectedEnd
        default: self = .invalidData
        }
    }
}

extension BinaryDecodable {
    /// Creates a value from `bytes`, all of which it must use.
    package init(deserializing bytes: some Collection<UInt8>, format: BinaryFormat? = nil)
        throws(DeserializationError)
    {
        let bytes = Array(bytes)
        do {
            var input = ParserSpan(bytes.span.bytes)
            try self.init(parsing: &input, format: format)
            guard input.isEmpty else { throw DeserializationError.trailingBytes }
        } catch {
            throw DeserializationError(error)
        }
    }
}
