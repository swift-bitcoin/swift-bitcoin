public import struct BitcoinBase.Script

/// Scripts from Miniscript expressions.
extension Script {
    /// The script of a Miniscript expression.
    public init(_ expression: Miniscript) {
        self.init(expression.compiled)
    }
}
