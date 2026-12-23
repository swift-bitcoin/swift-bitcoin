import BitcoinBase
import BitcoinCrypto
import Testing

/// The public serialization API. Bytes are passed as slices: in this package an `[UInt8]` argument would pick the
/// package-only binary decoding initializer instead.
struct SerializationTests {
    static let key = SecretKey().publicKey
    static let tx = Transaction(
        version: .v2,
        ins: [
            .init(outpoint: .coinbase, sequence: .final, script: [.zero], witness: .init([[1, 2, 3], []]))
        ],
        outs: [.init(value: 1_000, script: .payToTaproot(internalKey: key))])
    static let legacyTx = Transaction(ins: [.init(outpoint: .coinbase, script: [.constant(1)])], outs: [])

    @Test("A transaction round-trips with and without witness data")
    func transactionRoundTrip() throws {
        #expect(try Transaction(Self.tx.serialized[...]) == Self.tx)
        #expect(Self.tx.serialized(includingWitness: true) == Self.tx.serialized)

        let stripped = try Transaction(Self.tx.serialized(includingWitness: false)[...])
        #expect(stripped.id == Self.tx.id)
        #expect(!stripped.hasWitness)
        #expect(Self.tx.serialized.count > Self.tx.serialized(includingWitness: false).count)

        // Without witness data, both serializations are the same.
        #expect(Self.legacyTx.serialized == Self.legacyTx.serialized(includingWitness: false))
    }

    @Test("A transaction's serializations are what its identifiers hash")
    func transactionIdentifiers() {
        #expect(Self.tx.serialized(includingWitness: false).count * 3 + Self.tx.serialized.count == Self.tx.weight)
    }

    @Test("Deserializing a transaction rejects truncated and extra bytes")
    func transactionErrors() {
        let bytes = Self.tx.serialized
        #expect(throws: DeserializationError.unexpectedEnd) { try Transaction(bytes.dropLast()) }
        #expect(throws: DeserializationError.unexpectedEnd) { try Transaction([UInt8]()[...]) }
        #expect(throws: DeserializationError.trailingBytes) { try Transaction((bytes + [0])[...]) }
    }

    @Test("A block round-trips with and without witness data")
    func blockRoundTrip() throws {
        let block = try #require(Block(previous: .zero, merkleRoot: .zero, compactTarget: 0x207f_ffff, txs: [Self.tx]))
        #expect(try Block(block.serialized[...]) == block)
        let stripped = try Block(block.serialized(includingWitness: false)[...])
        #expect(stripped.txs.map(\.id) == block.txs.map(\.id))
        #expect(!stripped.txs[0].hasWitness)
        #expect(throws: DeserializationError.unexpectedEnd) { try Block(block.serialized.prefix(80)) }
        #expect(throws: DeserializationError.trailingBytes) { try Block((block.serialized + [0])[...]) }
    }

    @Test("A script round-trips, unparsable bytes included")
    func scriptRoundTrip() {
        let script = Script.payToTaproot(internalKey: Self.key)
        #expect(Script(script.serialized[...]) == script)

        // A 5-byte push with one byte of data.
        let truncated = Script([UInt8]([0x05, 0x01])[...])
        #expect(truncated.ops.isEmpty)
        #expect(truncated.unparsable == [0x05, 0x01])
        #expect(truncated.serialized == [0x05, 0x01])
    }

    @Test("A push with too much data for its opcode is written with the smallest one that fits")
    func oversizedPush() {
        let data = [UInt8](repeating: 1, count: 76)
        let script: Script = [.pushBytes(data)]
        #expect(script.serialized == [0x4c, 76] + data)
        #expect(Script(script.serialized[...]).ops == [.pushData1(data)])
        #expect(Script([.pushData1(.init(repeating: 1, count: 256))]).serialized.prefix(3) == [0x4d, 0x00, 0x01])
        #expect(Script([.pushBytes([])]).serialized == [0x00])
    }

    @Test("An operation with no encoding is written as OP_INVALIDOPCODE")
    func unencodableOperation() {
        #expect(Script([.constant(17), .success(1), .unknown(0)]).serialized == [0xff, 0xff, 0xff])
    }
}
