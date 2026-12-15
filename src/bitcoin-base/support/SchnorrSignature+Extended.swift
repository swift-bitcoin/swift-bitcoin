public import struct BitcoinCrypto.ECDSASignature // Internal
public import struct BitcoinCrypto.SchnorrSignature

extension SchnorrSignature {
    /// A signature with sighash type extension.
    public struct Extended: Equatable, Sendable {
        public init(_ sig: SchnorrSignature, sighashType: SighashType? = nil) {
            self.sig = sig
            self.sighashType = sighashType
        }

        public let sig: SchnorrSignature
        public let sighashType: SighashType?
    }
}

extension SchnorrSignature.Extended {
    init(_ data: [UInt8]) throws(ScriptError) {
        try self.init(data.span)
    }

    init(_ data: Span<UInt8>) throws(ScriptError) {
        let sighashType: SighashType?
        let sigSpan: Span<UInt8>

        // A 65-byte signature always drops its final byte before deciding whether it
        // encodes a sighash type. An undefined byte (including the default 0x00) is
        // therefore treated the same as a 64-byte default-sighash signature.
        switch data.count {
        case ECDSASignature.schnorrSignatureExtendedLength:
            sigSpan = data.extracting(0..<(data.count - 1))
            sighashType = SighashType(data[data.count - 1])
        case SchnorrSignature.schnorrSignatureLength:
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
        self.sig = sig
        self.sighashType = sighashType
    }

    public var data: [UInt8] {
        sig.data + sighashType.data
    }
}
