import Foundation

extension SignatureMessage.Taproot {
    struct Cache {
        init(
            shaPrevouts: [UInt8]? = nil, shaAmounts: [UInt8]? = nil, shaScriptPubKeys: [UInt8]? = nil,
            shaSequences: [UInt8]? = nil, shaOuts: [UInt8]? = nil
        ) {
            self.shaPrevouts = shaPrevouts
            self.shaAmounts = shaAmounts
            self.shaScriptPubKeys = shaScriptPubKeys
            self.shaSequences = shaSequences
            self.shaOuts = shaOuts
        }

        var shaPrevouts: [UInt8]?
        var shaAmounts: [UInt8]?
        var shaScriptPubKeys: [UInt8]?
        var shaSequences: [UInt8]?
        var shaOuts: [UInt8]?
        var shaPrevoutsHit: Bool = false
        var shaAmountsHit: Bool = false
        var shaScriptPubKeysHit: Bool = false
        var shaSequencesHit: Bool = false
        var shaOutsHit: Bool = false
    }
}

extension SignatureMessage.Taproot.Cache {
    mutating func resetHits() {
        shaPrevoutsHit = false
        shaAmountsHit = false
        shaScriptPubKeysHit = false
        shaSequencesHit = false
        shaOutsHit = false
    }
}
