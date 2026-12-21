public import enum BitcoinBase.OutputType
public import struct BitcoinBase.Script
public import BitcoinCrypto
public import struct BitcoinMiniscript.Miniscript

/// An output script descriptor.
///
/// Analog to Bitcoin Core's output descriptors, see `doc/descriptors.md` in Bitcoin Core and [BIP380](https://github.com/bitcoin/bips/blob/master/bip-0380.mediawiki). Covers the forms Bitcoin Core's `InferDescriptor()` produces from a standalone output script — `pk(K)`, `addr(A)`, `multi(...)`, `rawtr(K)` and `raw(H)` — and Miniscript descriptors: `wsh(MINISCRIPT)` ([BIP382](https://github.com/bitcoin/bips/blob/master/bip-0382.mediawiki)) and `tr(KEY)` or `tr(KEY,TREE)` ([BIP386](https://github.com/bitcoin/bips/blob/master/bip-0386.mediawiki)). Keys are hex public keys; extended keys and key origins aren't supported yet.
public enum Descriptor: Equatable, Sendable {
    /// Pay-to-pubkey output: `pk(K)` where `K` is a hex encoded public key.
    case pk([UInt8])

    /// An output whose script is only known through its address: `addr(A)` — public key hashes, script hashes and witness programs.
    case addr(String)

    /// Bare k-of-n multisig output: `multi(K_1,K_2,...)`.
    case multisig(required: Int, keys: [[UInt8]])

    /// A raw taproot output: `rawtr(K)` with the x-only output key, see [BIP394](https://github.com/bitcoin/bips/blob/master/bip-0394.mediawiki).
    case rawtr([UInt8])

    /// Any other script: `raw(H)`.
    case raw([UInt8])

    /// Pay to witness script hash of a Miniscript expression: `wsh(MINISCRIPT)`.
    case wsh(Miniscript)

    /// A taproot output, spendable with `internalKey` (x-only, even Y) or any leaf of `tree`: `tr(KEY)` or
    /// `tr(KEY,TREE)`.
    case tr(internalKey: PublicKey, tree: TapTree?)

    /// Infers the descriptor of an output script. Analog to Bitcoin Core's `InferDescriptor()`.
    ///
    /// Output types which cannot be described without additional information — the public key behind a pay-to-pubkey-hash output, the redeem script behind a script hash — fall back to ``addr`` with the output's address, as Bitcoin Core does. Scripts with no inferable form fall back to ``raw``.
    public init(_ script: Script, network: WalletNetwork = .mainnet) {
        let (type, solutions) = script.solveOutputType()
        switch type {
        case .pubkey:
            self = .pk(solutions[0])
        case .pubkeyHash:
            self = .addr(LegacyAddress(hash: solutions[0], isScript: false, mainnet: network == .mainnet).description)
        case .scriptHash:
            self = .addr(LegacyAddress(hash: solutions[0], isScript: true, mainnet: network == .mainnet).description)
        case .witnessV0KeyHash:
            self = .addr(try! SegwitAddressEncoder(hrp: network.bech32HRP, version: 0).encode(solutions[0]))
        case .witnessV1Taproot:
            self = .rawtr(solutions[0])
        case .multisig:
            let required = Int(solutions[0][0])
            let keys = solutions[1..<(solutions.count - 1)]
            self = .multisig(required: required, keys: Array(keys))
        default:
            self = .raw([UInt8](script.data))
        }
    }

    /// The descriptor without its checksum suffix.
    public var body: String {
        switch self {
        case .pk(let key):
            "pk(\(key.hex))"
        case .addr(let address):
            "addr(\(address))"
        case .multisig(let required, let keys):
            "multi(\(required),\(keys.map(\.hex).joined(separator: ",")))"
        case .rawtr(let outputKey):
            "rawtr(\(outputKey.hex))"
        case .raw(let script):
            "raw(\(script.hex))"
        case .wsh(let miniscript):
            "wsh(\(miniscript))"
        case .tr(let internalKey, let tree):
            if let tree { "tr(\(internalKey.xOnlyData.hex),\(tree))" } else { "tr(\(internalKey.xOnlyData.hex))" }
        }
    }

    /// The descriptor string including its checksum, as Bitcoin Core renders it, i.e. `…#checksum`.
    public var description: String {
        body + "#" + Self.checksum(body)
    }

    /// The 8-character checksum Bitcoin Core appends to descriptor strings, see `DescriptorChecksum` in Bitcoin Core's `script/descriptor.cpp`.
    ///
    /// Protects against typos and copy-paste errors: up to 4 errors are always detected in descriptors of up to 501 characters.
    public static func checksum(_ descriptor: String) -> String {
        let inputCharset =
            "0123456789()[],'/*abcdefgh@:$%{}"
            + "IJKLMNOPQRSTUVWXYZ&+-.;<=>?!^_|~"
            + "ijklmnopqrstuvwxyzABCDEFGH`#\"\\ "
        let checksumCharset = "qpzry9x8gf2tvdw0s3jn54khce6mua7l"

        func polyMod(_ c: UInt64, _ value: Int) -> UInt64 {
            let c0 = c >> 35
            var c = ((c & 0x7ffffffff) << 5) ^ UInt64(value)
            if c0 & 1 != 0 { c ^= 0xf5dee51989 }
            if c0 & 2 != 0 { c ^= 0xa9fdca3312 }
            if c0 & 4 != 0 { c ^= 0x1bab10e32d }
            if c0 & 8 != 0 { c ^= 0x3706b1677a }
            if c0 & 16 != 0 { c ^= 0x644d626ffd }
            return c
        }

        var c = UInt64(1)
        var cls = 0
        var clscount = 0
        for ch in descriptor {
            guard let pos = inputCharset.firstIndex(of: ch)?.utf16Offset(in: inputCharset) else {
                return ""
            }
            // Emit a symbol for the position inside the group, for every character.
            c = polyMod(c, pos & 31)
            // Accumulate the group numbers.
            cls = cls * 3 + (pos >> 5)
            clscount += 1
            if clscount == 3 {
                // Emit an extra symbol representing the group numbers, for every 3 characters.
                c = polyMod(c, cls)
                cls = 0
                clscount = 0
            }
        }
        if clscount > 0 { c = polyMod(c, cls) }
        // Shift further to determine the checksum.
        for _ in 0..<8 { c = polyMod(c, 0) }
        // Prevent appending zeroes from not affecting the checksum.
        c ^= 1
        var ret = ""
        for j in 0..<8 {
            let index = checksumCharset.index(checksumCharset.startIndex, offsetBy: Int((c >> (5 * (7 - j))) & 31))
            ret.append(checksumCharset[index])
        }
        return ret
    }
}
