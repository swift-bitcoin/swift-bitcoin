import BitcoinCrypto
package import BitcoinMiniscriptCore

package import struct BitcoinBase.Script

extension [SanityIssue] {
    package init(
        _ properties: MiniscriptProperties, _ ops: [Script.Operation], keys: [String], context: Miniscript.Context
    ) {
        self = properties.sanityIssues(context: context, resources: .init(properties, ops), keys: keys)
    }
}

extension ResourceUsage {
    package init(_ properties: MiniscriptProperties, _ ops: [Script.Operation]) {
        self.init(properties, scriptSize: Script(ops).binarySize, nonPushOperations: ops.count { !$0.isPush })
    }
}
