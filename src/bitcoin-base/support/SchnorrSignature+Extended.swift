public import struct BitcoinCrypto.ECDSASignature // Internal
public import struct BitcoinCrypto.SchnorrSignature

/// Signatures for taproot inputs.
extension SchnorrSignature {
    /// A signature with sighash type extension.
    public struct Extended: Equatable, Sendable {
        /// Pairs a signature with the sighash type it was made with.
        ///
        /// - Parameters:
        ///   - signature: The signature.
        ///   - sighashType: The sighash type, or `nil` for the default, `SIGHASH_DEFAULT`, which commits like
        ///     ``SighashType/all`` and adds no byte.
        public init(_ signature: SchnorrSignature, sighashType: SighashType? = nil) {
            self.signature = signature
            self.sighashType = sighashType
        }

        /// The signature.
        public let signature: SchnorrSignature
        /// The parts of the transaction the signature commits to, or `nil` for `SIGHASH_DEFAULT`.
        public let sighashType: SighashType?
    }
}

extension SchnorrSignature.Extended {
    init(_ data: [UInt8]) throws(ScriptError) {
        try self.init(data.span)
    }

    /// A signature as it appears in a witness, or `nil` if it isn't one: of the wrong length, or with an
    /// undefined sighash type.
    package init?(checking data: [UInt8]) {
        guard let signature = try? Self(data) else { return nil }
        self = signature
    }

    init(_ data: Span<UInt8>) throws(ScriptError) {
        let sighashType: SighashType?
        let sigSpan: Span<UInt8>

        switch data.count {
        case ECDSASignature.schnorrSignatureExtendedLength:
            // If the sig is 65 bytes long, return sig[64] ≠ 0x00 and Verify(q, hashTapSighash(0x00 || SigMsg(sig[64], 0)), sig[0:64]).
            // An explicit 0x00 is rejected, as is any hash type outside 0x01–0x03 and 0x81–0x83
            // (Bitcoin Core: SCRIPT_ERR_SCHNORR_SIG_HASHTYPE).
            sigSpan = data.extracting(0..<(data.count - 1))
            guard let explicitType = SighashType(data[data.count - 1]) else {
                throw ScriptError.invalidSchnorrSighashType
            }
            sighashType = explicitType
        case SchnorrSignature.byteCount:
            // If the sig is 64 bytes long, return Verify(q, hashTapSighash(0x00 || SigMsg(0x00, 0)), sig), where Verify is defined in BIP340.
            sigSpan = data
            sighashType = SighashType?.none
        default:
            // Otherwise, fail.
            throw ScriptError.invalidSchnorrSignatureFormat
        }

        guard let sig = SchnorrSignature(sigSpan) else {
            throw ScriptError.invalidSchnorrSignature
        }
        self.signature = sig
        self.sighashType = sighashType
    }

    /// The signature as it appears in a witness: 64 bytes for `SIGHASH_DEFAULT` (a `nil` sighash type), 65 bytes otherwise.
    public var serialized: [UInt8] {
        signature.data + (sighashType.map { [$0.value] } ?? [])
    }
}
