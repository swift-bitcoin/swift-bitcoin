public import struct BitcoinCrypto.ECDSASignature

/// Signatures for legacy and segwit version 0 inputs.
extension ECDSASignature {
    /// A signature with sighash type extension.
    public struct Extended: Equatable, Sendable {
        /// Pairs a signature with the sighash type it was made with.
        public init(_ signature: ECDSASignature, sighashType: SighashType) {
            self.signature = signature
            self.sighashType = sighashType
        }

        /// The signature.
        public let signature: ECDSASignature
        /// The parts of the transaction the signature commits to.
        public let sighashType: SighashType
    }
}

extension ECDSASignature.Extended {
    package init?(_ data: [UInt8], skipCheck: Bool = false) {
        self.init(data.span, skipCheck: skipCheck)
    }

    package init?(_ data: Span<UInt8>, skipCheck: Bool = false) {
        guard data.count > 0 else { return nil }
        let last = data[data.count - 1]
        guard let sig = ECDSASignature(derRepresentation: data.extracting(0..<(data.count - 1))) else {
            return nil
        }
        self.signature = sig
        let sighashType = SighashType(unchecked: last)
        if !skipCheck && !sighashType.isDefined {
            return nil
        }
        self.sighashType = sighashType
    }

    /// The signature as it appears in an input script or witness: DER followed by the sighash type byte.
    public var serialized: [UInt8] {
        signature.derRepresentation + sighashType.data
    }
}
