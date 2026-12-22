import BinaryParsing
import BitcoinCrypto
import Foundation

public enum PSBTMapError: Error {
    case /*invalidKeyType, invalidKeyData,*/ invalidKeyEncoding, invalidValueEncoding, invalidKeyPairEncoding,
        duplicateKey, missingDelimiter
}

struct PSBTMap: BinaryCodable {
    init(entries: [Key: [UInt8]]) {
        self.entries = entries
    }

    init(parsing input: inout ParserSpan, format: Never?) throws(PSBTMapError) {
        var lookAhead = input.parserRange
        guard let maybeDelimiter = try? UInt8(parsing: &input) else {
            throw .missingDelimiter
        }
        do {
            try input.seek(toRange: lookAhead)
        } catch {
            throw .missingDelimiter
        }

        var entries = [Key: [UInt8]]()
        var foundDelimiter = maybeDelimiter == Self.delimiter
        while !foundDelimiter {
            let keypair: Keypair
            do {
                keypair = try Keypair(parsing: &input)
            } catch let error as PSBTMapError {
                throw error
            } catch {
                throw .invalidKeyPairEncoding
            }
            guard entries[keypair.key] == nil else {
                throw .duplicateKey
            }
            entries[keypair.key] = keypair.value

            lookAhead = input.parserRange
            guard let maybeDelimiter = try? UInt8(parsing: &input) else {
                throw .missingDelimiter
            }
            do {
                try input.seek(toRange: lookAhead)
            } catch {
                throw .missingDelimiter
            }

            foundDelimiter = maybeDelimiter == Self.delimiter
        }
        do {
            _ = try UInt8(parsing: &input) // Consume delimiter
        } catch {
            throw .missingDelimiter
        }
        self.entries = entries
    }

    let entries: [Key: [UInt8]]

    /// The records by key type, then key data, so that a map always serializes the same.
    private var keypairs: [Keypair] {
        entries.sorted { lhs, rhs in
            guard lhs.key.type == rhs.key.type else { return lhs.key.type < rhs.key.type }
            return lhs.key.data.lexicographicallyPrecedes(rhs.key.data)
        }.map { Keypair(key: $0, value: $1) }
    }

    func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        for keypair in keypairs {
            counter.count(keypair)
        }
        counter.countSize(1) // delimiter
    }

    func encode(into out: inout OutputRawSpan, format: Never?) throws {
        for keypair in keypairs {
            try keypair.encode(into: &out)
        }
        out.append(Self.delimiter)
    }

    static let delimiter = UInt8(0x00)

    /// Reads a compact size that counts bytes of `input`, throwing `error` when there aren't that many.
    ///
    /// Lengths in a PSBT are untrusted: one of up to 2⁶⁴ - 1 mustn't overflow an `Int` or be taken on trust.
    static func length(parsing input: inout ParserSpan, else error: PSBTMapError) throws(PSBTMapError) -> Int {
        guard let length = try? VarInt.count(parsing: &input) else { throw error }
        return length
    }
}
