package import struct Crypto.HMAC
package import enum Crypto.Insecure
package import struct Crypto.SHA512

/// Insecure hash function still available as a SCRIPT operation code in Bitcoin.
package typealias SHA1 = Insecure.SHA1

/// Used indirectly by BIP32 and BIP39 implementations.
package typealias SHA512 = Crypto.SHA512

/// A hash-based message authentication algorithm used by BIP32 key derivation in Hierarchically Deterministic (HD) wallets.
package typealias HMAC = Crypto.HMAC
