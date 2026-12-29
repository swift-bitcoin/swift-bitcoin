import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBase

/// The review's appendix item: the taproot signature message hashed the annex without its compact-size
/// length prefix. BIP341 defines `sha_annex` as the SHA256 of `compact_size(size of annex) || annex`, where the
/// annex includes the mandatory `0x50` prefix. The expected sighash below was computed independently from the
/// BIP341 specification.
struct TaprootAnnexSighashTests {
    /// A key path spend of a taproot output with a 301-byte annex: its compact-size length is the three-byte
    /// `0xfd 0x2d 0x01`, which the hash must include.
    ///
    /// Fixture: version 2, one input (prevout `0x11…`, vout 0, empty scriptSig, final sequence), two outputs,
    /// locktime 0; the previous output is worth 10,000 sat of `OP_1 <0x22…>`.
    @Test("The annex is hashed with its compact-size length prefix")
    func annexSighash() throws {
        let txData =
            "0200000001" + String(repeating: "11", count: 32)
            + "0000000000ffffffff02"
            + "e803000000000000225120" + String(repeating: "22", count: 32)
            + "d007000000000000066a04deadbeef"
            + "00000000"

        var parsed = try Transaction(try #require([UInt8](hex: txData)))
        var ins = parsed.ins
        // A key path witness: the signature, then the 0x50-prefixed 301-byte annex.
        let witnessStack: [[UInt8]] = [
            [UInt8](repeating: 0x00, count: 64),
            [0x50] + [UInt8](repeating: 0xab, count: 300),
        ]
        ins[0].witness = Transaction.Witness(witnessStack)
        let tx = Transaction(version: parsed.version, locktime: parsed.locktime, ins: ins, outs: parsed.outs)

        let prevoutScriptData: [UInt8] = [0x51, 0x20] + [UInt8](repeating: 0x22, count: 32)
        let prevout = TransactionOutput(value: 10_000, script: try Script(prevoutScriptData))

        // The expected value: the signature message below, built field by field from the BIP341 specification
        // — with sha_annex over `compact_size(301) || annex` — under BIP340's
        // `TaggedHash("TapSighash", …) = SHA256(SHA256(tag) || SHA256(tag) || msg)`.
        let sighash = try tx.taprootSignatureHash(input: 0, sighashType: nil, prevouts: [prevout])
        #expect(
            sighash.hex == "b665eeb9ba04043656f719a48728c98ecb6236de98eb4f0ef3fc65e1cb21a84d")
    }
}
