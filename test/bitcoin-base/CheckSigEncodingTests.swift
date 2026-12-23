import BitcoinCrypto
import Testing

@testable import BitcoinBase

/// How `OP_CHECKSIG` treats an ECDSA signature that isn't DER, as Bitcoin Core does: an encoding error under the
/// strict-DER flags, checked on the raw bytes; otherwise a signature that doesn't verify.
struct CheckSigEncodingTests {
    /// Nine bytes that aren't DER, not even lax, then `SIGHASH_ALL`.
    private let notDER: [UInt8] = [0x31, 1, 2, 3, 4, 5, 6, 7, 8, 0x01]
    private let pubkey = SecretKey().publicKey.data

    @Test func withoutStrictDERItIsAnInvalidSignature() throws {
        // Before BIP66 a signature like this reached verification, which trapped on it.
        var runtime = ScriptRuntime([], tx: .empty, input: -1, prevouts: [])
        try runtime.run([.checkSig], stack: [notDER, pubkey])
        #expect(runtime.stack == [[]])
    }

    @Test(arguments: [ScriptConfig.strictDER, .lowS, .strictEncoding])
    func withStrictDERItIsAnEncodingError(_ config: ScriptConfig) {
        var runtime = ScriptRuntime(config, tx: .empty, input: -1, prevouts: [])
        #expect(throws: ScriptError.invalidSignatureEncoding) {
            try runtime.run([.checkSig], stack: [notDER, pubkey])
        }
    }

    @Test func aSighashTypeAloneIsAnEncodingError() {
        // One byte: the sighash type, with no signature before it.
        var runtime = ScriptRuntime(.strictDER, tx: .empty, input: -1, prevouts: [])
        #expect(throws: ScriptError.invalidSignatureEncoding) {
            try runtime.run([.checkSig], stack: [[0x01], pubkey])
        }
    }

    @Test func anEmptySignatureIsJustInvalid() throws {
        var runtime = ScriptRuntime(.strictDER, tx: .empty, input: -1, prevouts: [])
        try runtime.run([.checkSig], stack: [[], pubkey])
        #expect(runtime.stack == [[]])
    }
}
