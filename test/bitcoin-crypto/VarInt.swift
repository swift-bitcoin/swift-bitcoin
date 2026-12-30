import BinaryParsing
import Testing

@testable import BitcoinCrypto

// Values beyond 32-bit `Int`'s range have no `Int` on WebAssembly, so the deepest cases are native-only.
private var parsingArguments: [(value: Int, expectedBytes: Int)] {
    var arguments: [(value: Int, expectedBytes: Int)] = [
        (0, 1),
        (Int(UInt8.max) - 3, 1),
        (Int(UInt8.max) - 2, 3),
        (Int(UInt16.max), 3),
        (Int(UInt16.max) + 1, 5),
    ]
    #if !arch(wasm32)
        arguments.append((Int(UInt32.max), 5))
        arguments.append((Int(UInt32.max) + 1, 9))
        arguments.append((Int.max, 9))
    #endif
    return arguments
}

@Test(arguments: parsingArguments) func parsing(value: Int, expectedBytes: Int) throws {
    let varInt = VarInt(value)
    let data = varInt.data
    #expect(data.count == expectedBytes)

    // Swift Binary Parsing
    let data2 = try withTemporaryAllocation(byteCount: varInt.binarySize, alignment: 1) { span in
        try varInt.encode(into: &span)
        return [UInt8](span)
    }
    #expect(data2 == data)

    let data3 = try [UInt8](capacity: varInt.binarySize) { out in
        try varInt.encode(into: &out)
    }
    #expect(data3 == data)

    // Adding some garbage
    let dataPlus = data + [0xff, 0xff, 0xff, 0xff, 0xff]
    let varInt2 = try VarInt(dataPlus)
    #expect(varInt == varInt2)

    // Swift Binary Parsing
    // var input = ParserSpan(dataPlus.bytes)
    // let varInt3 = try VarInt(parsing: &input)
    let varInt3 = try dataPlus.withParserSpan { input in
        try VarInt(parsing: &input) // TODO-006: Drop explicit nil format argument
    }
    #expect(varInt == varInt3)

    let varInt4 = try VarInt(dataPlus)
    #expect(varInt == varInt4)
}

@Test(
    "Compact sizes in more bytes than they need are rejected, as in Bitcoin Core",
    arguments: [
        [0xfd, 0x05, 0x00], // 5
        [0xfd, 0xfc, 0x00], // 252, the largest 1-byte value
        [0xfe, 0xff, 0xff, 0x00, 0x00], // 65,535, the largest 3-byte value
        [0xfe, 0x00, 0x00, 0x00, 0x00],
        [0xff, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00], // UInt32.max, the largest 5-byte value
        [0xff, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
    ] as [[UInt8]])
func nonCanonical(data: [UInt8]) {
    #expect(throws: BinaryDecodingError.nonCanonicalCompactSize) { try VarInt(data) }
}

@Test(
    "The smallest value of each width is accepted",
    arguments: [
        ([0xfd, 0xfd, 0x00], 0xfd),
        ([0xfe, 0x00, 0x00, 0x01, 0x00], 0x1_0000),
        ([0xff, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00], 0x1_0000_0000),
    ] as [([UInt8], UInt64)])
func canonicalBoundaries(data: [UInt8], value: UInt64) throws {
    let varInt = try VarInt(data)
    #expect(varInt.rawValue == value)
    #expect(varInt.data == data)
}

@Test("A compact size larger than Int.max has no Int value instead of trapping")
func valueOutOfRange() throws {
    let largest = try VarInt([0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff])
    #expect(largest.rawValue == UInt64.max)
    #expect(largest.value == nil)

    let pastIntMax = VarInt(rawValue: UInt64(Int.max) + 1)
    #expect(pastIntMax.value == nil)
    #expect(VarInt(rawValue: UInt64(Int.max)).value == Int.max)
    #expect(VarInt(rawValue: 0).value == 0)
}
