import BinaryParsing
import BitcoinBase
import BitcoinCrypto
import Foundation

struct BlockUndo: Equatable, Sendable {
    let spentCoins: [UnspentOutput?]
}

extension BlockUndo: BinaryCodable {
    init(parsing input: inout ParserSpan, format: Never?) throws {
        // TODO-073: Include network magic in block undo format
        // let magic = Int(try UInt32(parsingLittleEndian: &input))
        // guard magic == magicBytes else {
        //     throw BinaryDecodingError.invalidMessageStart
        // }

        let length = Int(try UInt32(parsingLittleEndian: &input))
        var trimmedInput = try input.sliceSpan(byteCount: length)
        spentCoins = try .init(parsing: &trimmedInput)
        try input.seek(toAbsoluteOffset: trimmedInput.endPosition)
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: Never?) {
        counter.count(UInt32.self)
        counter.count(spentCoins)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(UInt32(binarySize - MemoryLayout<UInt32>.size), as: UInt32.self, .littleEndian)
        try spentCoins.encode(into: &out)
    }
}
