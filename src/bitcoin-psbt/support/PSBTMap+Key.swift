import BinaryParsing
import BitcoinCrypto
import Foundation

extension PSBTMap {
    struct Key: Equatable, Hashable, BinaryCodable {
        init<K: PSBTKeyType>(_ type: K, data: [UInt8] = []) where K.RawValue == Int {
            self.type = type.rawValue
            self.data = data
        }

        init(type: Int, data: [UInt8]) {
            self.type = type
            self.data = data
        }

        init(parsing input: inout ParserSpan, format: Never?) throws(PSBTMapError) {
            let keySize = try PSBTMap.length(parsing: &input, else: .invalidKeyEncoding)
            let countBeforeType = input.count
            guard let type = try? VarInt(parsing: &input) else { throw .invalidKeyEncoding }
            let typeSize = countBeforeType - input.count
            // The key type must fit in the key, be minimally encoded (BIP174) and fit in an `Int`.
            guard typeSize <= keySize, type.rawValue <= UInt64(Int.max), typeSize == VarInt(type.value).binarySize
            else { throw .invalidKeyEncoding }
            self.type = type.value
            do {
                data = try [UInt8](parsing: &input, byteCount: keySize - typeSize)
            } catch {
                throw .invalidKeyEncoding
            }
        }

        let type: Int
        let data: [UInt8]

        func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
            let type = VarInt(type)
            let keySize = VarInt(type.binarySize + data.count)
            counter.count(keySize)
            counter.count(type)
            counter.count(data)
        }

        func encode(into out: inout OutputRawSpan, format: Never?) throws {
            let type = VarInt(type)
            let keySize = VarInt(type.binarySize + data.count)
            try keySize.encode(into: &out)
            try type.encode(into: &out)
            out.append(contentsOf: data)
        }
    }
}
