public enum ParseError: Error, Equatable {
    case emptyExpression
    // Parsing
    case missingWrapperArgument, invalidWrapperArgument, missingFragmentArguments, invalidFragmentArguments,
        invalidFragmentArgument, unrecognizedSymbol, unrecognizedSymbolsAtEnd
    // Evaluating
    case wrongArgumentCount(fragment: String)
    case unrecognizedWrapper(String)
    case unrecognizedFragment(String)
    case invalidWrapperArgumentType, invalidFragmentArgumentType
    case invalidArgumentValue
    /// The top-level expression must be of type `B`.
    case invalidTopLevelType
    /// A ``VerifiedO``, ``VerifiedN`` or ``VerifiedD`` claim that doesn't hold.
    case missingProperty(TypeModifier)
    /// A fragment that isn't available in the script context, such as `multi` in Tapscript.
    case invalidContext(fragment: String)
    // Decoding scripts
    /// The script isn't the encoding of any Miniscript expression in its context, or not the canonical one.
    case invalidScript
    /// The script has a `pk_h` whose key hash matches none of the keys given to the decoder.
    case unknownKeyHash([UInt8])
    /// `expr_raw_pkh(H)`, a key known only by its hash, where raw key hashes weren't allowed. They aren't part of the
    /// Miniscript specification; see `allowRawKeyHashes`.
    case rawKeyHashNotAllowed
}
