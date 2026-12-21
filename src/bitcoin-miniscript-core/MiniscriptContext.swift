/// The script context a Miniscript is used in. Miniscript is only defined inside `wsh()` (BIP 382) and `tr()`
/// (BIP 386) descriptors.
public enum MiniscriptContext: Sendable, Equatable {
    /// Pay-to-witness-script-hash (segwit v0).
    case p2wsh
    /// Tapscript (BIP 342), the leaf scripts of a taproot output.
    case tapscript

    /// Length of a key in this context: 33-byte compressed keys in P2WSH, 32-byte x-only keys in Tapscript.
    package var keyLength: Int {
        switch self {
        case .p2wsh: 33
        case .tapscript: 32
        }
    }
}
