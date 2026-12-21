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
}
