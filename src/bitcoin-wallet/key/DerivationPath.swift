import Foundation

package import struct BinaryParsing.ParserSpan
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter

public struct DerivationPath: Hashable, Sendable {
    /// Creates a derivation path from a key fingerprint and its (optionally hardened) step indices.
    public init(fingerprint: Fingerprint, indices: [Int], harden: [Bool]? = nil) {
        let resolvedHarden: [Bool]
        if let harden {
            precondition(harden.count == indices.count)
            resolvedHarden = harden
        } else {
            resolvedHarden = .init(repeating: false, count: indices.count)
        }
        self.fingerprint = fingerprint
        self.indices = zip(indices, resolvedHarden).map { i, h in
            precondition(i < (1 << 31))
            return h ? (1 << 31) + i : i
        }
    }

    /// The fingerprint of the key the path starts at, as a master key.
    public let fingerprint: Fingerprint
    public let indices: [Int]
}

extension DerivationPath: BinaryCodable {
    public enum DecodingError: Error {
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
        indices = indicesRaw.map { Int($0) }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
        counter.countSize(MemoryLayout<UInt32>.size * indices.count)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        fingerprint.encode(into: &out)
        for i in indices.map(UInt32.init) {
            out.append(i, as: UInt32.self, .littleEndian)
        }
    }
}
