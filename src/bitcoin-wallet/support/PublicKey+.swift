import BinaryParsing
import BitcoinCrypto
import Crypto
import Foundation

extension PublicKey {
    /// Forces the parity to be even-y for uses in ``TaprootAddress``.
    var xOnlyNormalized: Self? {
        if hasEvenY {
            self
        } else if let normalized = PublicKey(xOnly: xOnlyData.span) {
            normalized
        } else {
            .none
        }
    }

    var id: [UInt8] {
        [UInt8](Hash160.hash(data: data))
    }

    package var fingerprint: Int {
        let fingerprint32 = try! id.withParserSpan { input in
            try UInt32(parsingLittleEndian: &input)
        }
        return Int(fingerprint32)
    }
}
