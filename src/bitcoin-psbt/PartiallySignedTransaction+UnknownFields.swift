extension PartiallySignedTransaction {
    /// The key of a field whose type this implementation doesn't know.
    ///
    /// The keys of ``PartiallySignedTransaction/unknownFields``, ``Input/unknownFields`` and
    /// ``Output/unknownFields``.
    public struct UnknownKey: Hashable, Sendable {
        /// The key type.
        public let type: Int
        /// The key data, which can be empty.
        public let keyData: [UInt8]

        init(_ key: PSBTMap.Key) {
            type = key.type
            keyData = key.data
        }
    }

    /// The global fields of types this implementation doesn't know, by key, which it keeps as they are (BIP174).
    public var unknownFields: [UnknownKey: [UInt8]] { Self.unknownFields(additionalTypes) }

    static func unknownFields(_ values: KeyedValues) -> [UnknownKey: [UInt8]] {
        Dictionary(uniqueKeysWithValues: values.map { (UnknownKey($0.key), $0.value) })
    }
}

extension PartiallySignedTransaction.Input {
    /// The input's fields of types this implementation doesn't know, by key, which it keeps as they are (BIP174).
    public var unknownFields: [PartiallySignedTransaction.UnknownKey: [UInt8]] {
        PartiallySignedTransaction.unknownFields(additionalTypes)
    }
}

extension PartiallySignedTransaction.Output {
    /// The output's fields of types this implementation doesn't know, by key, which it keeps as they are (BIP174).
    public var unknownFields: [PartiallySignedTransaction.UnknownKey: [UInt8]] {
        PartiallySignedTransaction.unknownFields(additionalTypes)
    }
}
