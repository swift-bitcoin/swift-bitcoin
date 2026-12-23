extension PartiallySignedTransaction {
    /// The key of a proprietary field: whose field it is, its subtype, and the subtype's key data.
    ///
    /// BIP174 sets aside a key type in each map for proprietary use: `PSBT_GLOBAL_PROPRIETARY`,
    /// `PSBT_IN_PROPRIETARY` and `PSBT_OUT_PROPRIETARY`. A proprietary field's key data starts with an identifier,
    /// which says whose the field is, such as a company's name, followed by a subtype and the subtype's own key
    /// data. The keys of ``PartiallySignedTransaction/proprietaryFields``, ``Input/proprietaryFields`` and
    /// ``Output/proprietaryFields``:
    ///
    /// ```swift
    /// let key = PartiallySignedTransaction.ProprietaryKey(identifier: Array("example".utf8), subtype: 1)
    /// psbt[input: 0].proprietaryFields[key] = value
    /// ```
    public struct ProprietaryKey: Hashable, Sendable {
        /// Creates a proprietary key.
        ///
        /// - Parameters:
        ///   - identifier: Whose field it is, as a company's name; can be empty.
        ///   - subtype: The field's subtype, which the identifier's owner defines.
        ///   - keyData: The subtype's key data, which can be empty.
        /// - Precondition: `subtype` isn't negative.
        public init(identifier: [UInt8], subtype: Int, keyData: [UInt8] = []) {
            precondition(subtype >= 0, "A proprietary subtype is a compact size, which isn't negative.")
            self.identifier = identifier
            self.subtype = subtype
            self.keyData = keyData
        }

        /// Whose field it is, as a company's name; can be empty.
        public let identifier: [UInt8]
        /// The field's subtype, which the identifier's owner defines.
        public let subtype: Int
        /// The subtype's key data, which can be empty.
        public let keyData: [UInt8]
    }
}
