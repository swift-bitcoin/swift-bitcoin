public import struct BitcoinBase.Script

extension Script {
    public init(_ expression: Miniscript) {
        self.init(expression.evaluated)
    }
}
