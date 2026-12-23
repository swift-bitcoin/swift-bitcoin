import BitcoinBase
import Foundation

/// Script standardness.
extension Script {
    // bool IsStandard(const CScript& scriptPubKey, TxoutType& whichType)
    func isStandard() -> OutputTemplate? {
        let template = outputTemplate
        switch template {
        case .nonStandard:
            return nil
        case .payToMultisig(let m, let keys):
            // Support up to x-of-3 multisig txns as standard
            let n = keys.count
            guard n >= 1, n <= 3, m >= 1, m <= n else { return nil }
            return template
        default:
            return template
        }
    }
}
