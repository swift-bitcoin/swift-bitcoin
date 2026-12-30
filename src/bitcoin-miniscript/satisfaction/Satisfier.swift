public import BitcoinCrypto
import Crypto

public import struct BitcoinBase.Transaction

/// Whether a satisfier can provide a value: a signature or a preimage.
public enum Availability<Value: Sendable>: Sendable {
    /// The value is available.
    case available(Value)
    /// Possibly available, for example a signature that will be added later. The value is a placeholder of the right
    /// size, so satisfactions built with it give the witness size.
    case maybe(Value)
    /// The value isn't available.
    case unavailable
}

extension Availability: Equatable where Value: Equatable {}

/// A hash function of the `sha256`, `hash256`, `ripemd160` and `hash160` fragments.
public enum HashFunction: Sendable {
    /// SHA-256.
    case sha256
    /// Double SHA-256.
    case hash256
    /// RIPEMD-160.
    case ripemd160
    /// RIPEMD-160 of SHA-256.
    case hash160

    /// The hash of `data` under this function.
    public func hash(_ data: [UInt8]) -> [UInt8] {
        switch self {
        case .sha256: [UInt8](BitcoinCrypto::SHA256.hash(data: data))
        case .hash256: [UInt8](BitcoinCrypto::SHA256d.hash(data: data))
        case .ripemd160: [UInt8](BitcoinCrypto::RIPEMD160.hash(data: data))
        case .hash160: [UInt8](BitcoinCrypto::Hash160.hash(data: data))
        }
    }
}

/// What the spender has to satisfy a Miniscript expression: signatures, hash preimages and timelocks.
///
/// Every requirement has a default that provides nothing, so a satisfier only implements what it has.
public protocol MiniscriptSatisfier {
    /// A signature by `key` for the spending transaction, serialized as it goes in the witness (with its sighash
    /// type byte where there is one).
    ///
    /// In Tapscript, keys are x-only: `key` is the key with that x coordinate and an even Y coordinate.
    func signature(for key: PublicKey, in context: Miniscript.Context) -> Availability<[UInt8]>
    /// A 32-byte preimage of `hash` under `function`.
    func preimage(for hash: [UInt8], _ function: HashFunction) -> Availability<[UInt8]>
    /// Whether the spending input's sequence satisfies `older(n)`.
    func checkOlder(_ n: Int) -> Bool
    /// Whether the spending transaction's lock time satisfies `after(n)`.
    func checkAfter(_ n: Int) -> Bool
    /// The key whose HASH160 (of its encoding in `context`) is `hash`, for `expr_raw_pkh(H)`.
    func publicKey(forKeyHash hash: [UInt8], in context: Miniscript.Context) -> PublicKey?
}

extension MiniscriptSatisfier {
    /// No signature.
    public func signature(for key: PublicKey, in context: Miniscript.Context) -> Availability<[UInt8]> { .unavailable }
    /// No preimage.
    public func preimage(for hash: [UInt8], _ function: HashFunction) -> Availability<[UInt8]> { .unavailable }
    /// Not satisfied.
    public func checkOlder(_ n: Int) -> Bool { false }
    /// Not satisfied.
    public func checkAfter(_ n: Int) -> Bool { false }
    /// No key.
    public func publicKey(forKeyHash hash: [UInt8], in context: Miniscript.Context) -> PublicKey? { nil }
}

/// A satisfier from known signatures, preimages and the spending transaction's timelock fields.
public struct Satisfier: MiniscriptSatisfier, Sendable {
    /// - Parameters:
    ///   - signatures: Signatures by key, serialized as they go in the witness.
    ///   - preimages: Known 32-byte preimages; each one answers every hash function it matches.
    ///   - sequence: The spending input's sequence, for `older`, or `nil` if relative lock times don't apply: they
    ///     need a transaction of version 2 or higher.
    ///   - locktime: The spending transaction's lock time, for `after`, or `nil` if it doesn't apply: it needs an
    ///     input sequence that isn't final.
    public init(
        signatures: [PublicKey: [UInt8]] = [:], preimages: [[UInt8]] = [], sequence: Transaction.Input.Sequence? = nil,
        locktime: Transaction.Locktime? = nil
    ) {
        self.signatures = signatures
        self.preimages = preimages
        self.sequence = sequence
        self.locktime = locktime
    }

    /// Signatures by key, serialized as they go in the witness.
    public var signatures: [PublicKey: [UInt8]]
    /// Known 32-byte preimages; each one answers every hash function it matches.
    public var preimages: [[UInt8]]
    /// The spending input's sequence, for `older`, or `nil` if relative lock times don't apply.
    public var sequence: Transaction.Input.Sequence?
    /// The spending transaction's lock time, for `after`, or `nil` if it doesn't apply.
    public var locktime: Transaction.Locktime?

    /// The signature for `key`, which in Tapscript matches any key with the same x coordinate.
    public func signature(for key: PublicKey, in context: Miniscript.Context) -> Availability<[UInt8]> {
        let signature =
            switch context {
            case .p2wsh: signatures[key]
            case .tapscript: signatures.first { $0.key.xOnlyData == key.xOnlyData }?.value
            }
        return signature.map { .available($0) } ?? .unavailable
    }

    /// One of the keys with a signature.
    public func publicKey(forKeyHash hash: [UInt8], in context: Miniscript.Context) -> PublicKey? {
        signatures.keys.first { [UInt8](BitcoinCrypto::Hash160.hash(data: context.keyData($0))) == hash }
    }

    /// The first of the preimages that is 32 bytes long and hashes to `hash` under `function`.
    public func preimage(for hash: [UInt8], _ function: HashFunction) -> Availability<[UInt8]> {
        preimages.first { $0.count == 32 && function.hash($0) == hash }.map { .available($0) } ?? .unavailable
    }

    /// BIP 68 and BIP 112: the lock is enabled, of the same kind (blocks or time), and at least `n`.
    public func checkOlder(_ n: Int) -> Bool {
        guard let sequence, let required = Transaction.Input.Sequence(rawValue: n) else { return false }
        if let blocks = required.locktimeBlocks { return sequence.locktimeBlocks.map { blocks <= $0 } ?? false }
        if let seconds = required.locktimeSeconds { return sequence.locktimeSeconds.map { seconds <= $0 } ?? false }
        return false
    }

    /// BIP 65: the lock time is of the same kind (height or time) and at least `n`.
    public func checkAfter(_ n: Int) -> Bool {
        guard let locktime, let required = Transaction.Locktime(rawValue: n) else { return false }
        if let height = required.blockHeight { return locktime.blockHeight.map { height <= $0 } ?? false }
        if let time = required.secondsSince1970Value {
            return locktime.secondsSince1970Value.map { time <= $0 } ?? false
        }
        return false
    }
}
