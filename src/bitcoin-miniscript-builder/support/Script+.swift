public import struct BitcoinBase.Script

/// Creating a script from a DSL expression.
extension Script {
    /// Creates the script that `expression` compiles to.
    ///
    /// Miniscript requires the top-level expression to be of type `B`.
    public init(_ expression: any ExpB) {
        self.init(expression.compiled)
    }
}
