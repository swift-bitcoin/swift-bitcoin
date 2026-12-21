public import struct BitcoinBase.Script

extension Script {
    /// Miniscript requires the top-level expression to be of type `B`.
    public init(_ expression: any ExpB) {
        self.init(expression.compiled)
    }

    public init(_ expression: Miniscript) {
        self.init(expression.evaluated)
    }
}
