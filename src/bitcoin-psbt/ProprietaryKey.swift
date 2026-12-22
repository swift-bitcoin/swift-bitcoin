/// The proprietary fields of a map, by identifier and then by key.
///
/// BIP174 sets aside a key type in each map for proprietary use. The key data of such a field starts with an
/// identifier, which says whose the field is, followed by a subtype and the subtype's key data:
///
/// ```swift
/// let key = ProprietaryKey(type: 1, data: [])
/// psbt[input: 0].proprietaryInfo[Array("example".utf8), default: [:]][key] = value
/// ```
public typealias ProprietaryInfo = [ProprietaryID: [ProprietaryKey: ProprietaryValue]]
/// The identifier of a proprietary field: who it belongs to, such as a company's name.
public typealias ProprietaryID = [UInt8]
/// The subtype of a proprietary field.
public typealias ProprietaryKeyType = Int
/// The value of a proprietary field.
public typealias ProprietaryValue = [UInt8]

/// The subtype and key data of a proprietary field, which follow its identifier.
///
/// Proprietary fields are `PSBT_GLOBAL_PROPRIETARY`, `PSBT_IN_PROPRIETARY` and `PSBT_OUT_PROPRIETARY`; see
/// ``ProprietaryInfo``.
public struct ProprietaryKey: Hashable, Sendable {
    /// Creates a proprietary key.
    ///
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
