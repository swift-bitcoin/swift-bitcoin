import BitcoinCrypto
import Testing

@testable import BitcoinBase

struct SchnorrSignatureExtendedTests {
    private let signatureBytes = (0..<64).map { UInt8($0) }

    @Test("64-byte Schnorr signatures use the default sighash type")
    func defaultWithoutMarker() throws {
        let sig = SchnorrSignature(signatureBytes)!
        let extended = try SchnorrSignature.Extended(signatureBytes)

        #expect(extended.sig == sig)
        #expect(extended.sighashType == nil)
    }

    @Test("The default 0x00 sighash marker is tolerated")
    func defaultWithMarker() throws {
        let sig = SchnorrSignature(signatureBytes)!
        let data = sig.data + [0x00]

        let extendedFromArray = try SchnorrSignature.Extended(data)
        let extendedFromSpan = try SchnorrSignature.Extended(data.span)

        #expect(extendedFromArray.sig == sig)
        #expect(extendedFromArray.sighashType == nil)
        #expect(extendedFromSpan == extendedFromArray)
    }

    @Test("An undefined sighash marker is treated as default")
    func undefinedMarker() throws {
        let sig = SchnorrSignature(signatureBytes)!
        let extended = try SchnorrSignature.Extended(sig.data + [0xff])

        #expect(extended.sig == sig)
        #expect(extended.sighashType == nil)
    }

    @Test("A defined sighash marker is preserved")
    func definedMarker() throws {
        let sig = SchnorrSignature(signatureBytes)!
        let extended = try SchnorrSignature.Extended(sig.data + [0x01])

        #expect(extended.sig == sig)
        #expect(extended.sighashType == .all)
    }
}
