import CSECP256K1

/// Elliptic curve SECP256K1 secret key.
public struct SecretKey: Equatable, Hashable, Sendable, CustomStringConvertible {
    /// Uses global secp256k1 signing context.
    public init() {
        var bytes: [UInt8]
        repeat {
            bytes = getRandomBytes(32)
        } while eccSigningContext.ecSeckeyVerify(bytes.span) == 0
        self.data = bytes
    }

    /// Uses global secp256k1 signing context.
    public init?(_ data: Span<UInt8>) {
        guard data.count == Self.keyLength else {
            return nil
        }
        guard eccSigningContext.ecSeckeyVerify(data) != 0 else {
            return nil
        }
        self.data = [UInt8](data.bytes)
    }

    public init?(_ data: [UInt8]) {
        self.init(data.span)
    }

    public init?(_ hex: String) {
        guard let data = [UInt8](hex: hex) else {
            return nil
        }
        self.init(data)
    }

    public let data: [UInt8]

    public var description: String { data.hex }

    public var pubkey: PublicKey { .init(self) }

    /// The BIP340 x-only public key of this secret key — i.e. requiring an even Y coordinate.
    public var xOnlyPubkey: PublicKey { .init(self, requireEvenY: true) }

    public func sign(_ message: String, signatureFormat: ECDSASignature.Format = .full) -> ECDSASignature? {
        .init(message: message, secretKey: self, format: signatureFormat)
    }

    public func sign(hash: Span<UInt8>, signatureFormat: ECDSASignature.Format = .full) -> ECDSASignature {
        .init(hash: hash, secretKey: self, format: signatureFormat)
    }

    public func sign(hash: [UInt8], signatureFormat: ECDSASignature.Format = .full) -> ECDSASignature {
        sign(hash: hash.span, signatureFormat: signatureFormat)
    }

    public func signSchnorr(_ message: String) -> SchnorrSignature? {
        .init(message: message, secretKey: self)
    }

    public func signSchnorr(hash: Span<UInt8>) -> SchnorrSignature {
        .init(hash: hash, secretKey: self)
    }

    public func signSchnorr(hash: [UInt8]) -> SchnorrSignature {
        signSchnorr(hash: hash.span)
    }

    /// BIP32: Used to derive private keys.
    ///
    /// Returns `nil` unless `tweak` is 32 bytes and a valid tweak for this key: a number below the curve order that,
    /// added to this key, doesn't give zero. BIP32 skips to the next index when this happens.
    public func tweak(_ tweak: Span<UInt8>) -> SecretKey? {
        guard tweak.count == 32 else { return nil }
        var secretKeyBytes = data
        var secretKeyBytesSpan = secretKeyBytes.mutableSpan
        guard eccSigningContext.ecSeckeyTweakAdd(seckey: &secretKeyBytesSpan, tweak32: tweak) != 0 else {
            return nil
        }
        return Self(secretKeyBytes.span)
    }

    public func signRecoverable(_ message: String, recoverCompressedKeys: Bool = true) -> RecoverableSignature? {
        .init(message: message, secretKey: self, recoverCompressedKeys: recoverCompressedKeys)
    }

    /// BIP32: Used to derive private keys. Returns `nil` for a tweak that isn't valid, as the `Span` overload does.
    public func tweak(_ tweak: [UInt8]) -> SecretKey? {
        self.tweak(tweak.span)
    }

    /// There is no such thing as an x-only _secret_ key. This is to differenciate taproot x-only tweaking from BIP32 derivation EC tweaking. This functions is used in BIP341 tests.
    ///
    /// Returns `nil` unless `tweak` is 32 bytes and a valid tweak for this key (BIP341).
    public func tweakXOnly(_ tweak: Span<UInt8>) -> SecretKey? {
        guard tweak.count == 32 else { return nil }
        var keypair = CollectionOfOne(Keypair())
        var keypairSpan = keypair.mutableSpan
        guard eccSigningContext.keypairCreate(keypair: &keypairSpan, seckey: data.span) != 0 else {
            preconditionFailure()
        }

        // Tweak the keypair
        guard SECP256K1Context.shared.keypairXOnlyTweakAdd(keypair: &keypairSpan, tweak32: tweak) != 0 else {
            return nil
        }

        var tweakedSecretKey = [UInt8](repeating: 0, count: 32)
        var tweakedSecretKeySpan = tweakedSecretKey.mutableSpan
        guard SECP256K1Context.shared.keypairSec(seckey: &tweakedSecretKeySpan, keypair: keypair.span) != 0 else {
            preconditionFailure()
        }
        // Result output
        return Self(tweakedSecretKey.span)
    }

    public func tweakXOnly(_ tweak: [UInt8]) -> SecretKey? {
        self.tweakXOnly(tweak.span)
    }

    public static let keyLength = 32
}
