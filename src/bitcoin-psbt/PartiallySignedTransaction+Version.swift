package import struct BinaryParsing.ParserSpan
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter

extension PartiallySignedTransaction {
    /// The version of a PSBT.
    ///
    /// A ``PartiallySignedTransaction`` of either version has the same properties and methods. Only version 2
    /// PSBTs let constructors add and remove inputs and outputs.
    public enum Version: Int, Equatable, Sendable, BinaryCodable {
        /// Parses a version from its serialization, a 32-bit little-endian integer.
        package init(parsing input: inout ParserSpan, format: Never?) throws(PartiallySignedTransactionError) {
            let value: UInt32
            do {
                value = try .init(parsingLittleEndian: &input)
            } catch {
                throw .invalidValue(.global(.version))
            }
            guard let version = Int(exactly: value).flatMap(Self.init(rawValue:)) else {
                throw .unsupportedVersion
            }
            self = version
        }

        /// Version 0, of BIP174: the PSBT holds its unsigned transaction, whose inputs and outputs are fixed.
        case v0 = 0
        /// Version 2, of BIP370: the PSBT holds each input's and output's fields in its map, and constructors may add
        /// inputs and outputs.
        case v2 = 2

        private var value: UInt32 {
            UInt32(rawValue)
        }

        /// Counts the bytes of the version's serialization.
        package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
            counter.count(UInt32.self)
        }

        /// Writes the version's serialization, a 32-bit little-endian integer, to `out`.
        package func encode(into out: inout OutputRawSpan, format: Never?) throws {
            out.append(value, as: UInt32.self, .littleEndian)
        }
    }
}
