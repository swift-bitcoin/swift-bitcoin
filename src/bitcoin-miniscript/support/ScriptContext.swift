public import BitcoinMiniscriptCore

package import struct BitcoinCrypto.PublicKey

extension Miniscript {
    /// The script context a Miniscript is used in.
    public typealias Context = MiniscriptContext
}

extension MiniscriptContext {
    /// Encoding of keys in scripts and Miniscript strings: 33-byte compressed keys in P2WSH, 32-byte x-only keys in
    /// Tapscript.
    package func keyData(_ key: PublicKey) -> [UInt8] {
        switch self {
        case .p2wsh: key.compressedData!
        case .tapscript: Array(key.xOnlyData)
        }
    }

    /// Parses a key in this context's encoding.
    package func key(_ data: [UInt8]) -> PublicKey? {
        switch self {
        case .p2wsh: PublicKey(compressed: data)
        case .tapscript: PublicKey(xOnly: data)
        }
    }
}
