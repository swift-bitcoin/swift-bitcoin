public typealias ProprietaryInfo = [ProprietaryID: [ProprietaryKey: ProprietaryValue]]
public typealias ProprietaryID = [UInt8]
public typealias ProprietaryKeyType = Int
public typealias ProprietaryValue = [UInt8]

/// The subtype and key data of a proprietary field, after its identifier (`PSBT_GLOBAL_PROPRIETARY`,
/// `PSBT_IN_PROPRIETARY`, `PSBT_OUT_PROPRIETARY`).
public struct ProprietaryKey: Hashable, Sendable {
    /// Creates a proprietary key.
    /// - Parameters:
    ///   - type: The subtype.
    ///   - data: The key data, which can be empty.
    /// - Precondition: `type` isn't negative.
    public init(type: ProprietaryKeyType, data: [UInt8]) {
        precondition(type >= 0)
        self.type = type
        self.data = data
    }

    init(_ subkey: PSBTMap.Key) {
        type = subkey.type
        data = subkey.data
    }

    /// The subtype.
    public let type: ProprietaryKeyType
    /// The key data.
    public let data: [UInt8]
}
