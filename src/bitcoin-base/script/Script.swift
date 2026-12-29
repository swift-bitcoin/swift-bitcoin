import Crypto

package import struct BinaryParsing.ParserSpan
public import typealias BitcoinCrypto.BinaryCodable
public import struct BitcoinCrypto.BinarySizeCounter
public import struct BitcoinCrypto.Hash160 // Internal
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.RIPEMD160 // Internal
public import typealias BitcoinCrypto.SHA256 // Internal
public import struct BitcoinCrypto.SHA256d // Internal
public import struct BitcoinCrypto.VarInt // Internal

/// A fully decoded Bitcoin script and its associated signature version.
///
/// If there is a portion of the data that cannot be parsed it will be stored in ``Script/unparsable``.
public struct Script: Hashable, Sendable {
    // MARK: - Initializers

    /// Creates a script from a list of operations.
    /// - Parameters:
    ///   - ops: A sequence of script operations.
    public init(_ ops: [Script.Operation]) {
        self.ops = ops
        self.unparsable = []
    }

    // MARK: - Instance Properties

    /// List of all decoded script operations.
    public var ops: [Script.Operation]

    /// The portion of the original script data that could not be decoded into operations.
    public var unparsable: [UInt8]

    // MARK: - Computed Properties

    /// Attempts to parse the script and return its assembly representation. Otherwise returns an empty string.
    ///
    /// Analog to Bitcoin Core's `ScriptToAsmStr()`. Pass `attemptSighashDecode` for scripts which may contain
    /// signatures (i.e. scriptSigs) to annotate the sighash type of strictly-encoded signatures.
    public func asm(_ sigVersion: SigVersion = .witnessV1, attemptSighashDecode: Bool = false) -> String {
        // Analog to Bitcoin Core's `ScriptToAsmStr()`: no sighash decoding for unspendable scripts.
        let decodeSighash = attemptSighashDecode && !isUnspendable
        var parts = ops.map { $0.asm(sigVersion, attemptSighashDecode: decodeSighash) }
        if !unparsable.isEmpty {
            parts.append(unparsable.hex)
        }
        return parts.joined(separator: " ")
    }

    var isEmpty: Bool {
        ops.isEmpty && unparsable.isEmpty
    }

    /// Whether every operation pushes data (BIP62), as an input script must for pay-to-script-hash.
    public var isPushOnly: Bool {
        ops.allSatisfy(\.isPush) && unparsable.isEmpty
    }

    /// Whether the script is guaranteed to fail at execution, regardless of the initial stack. This allows outputs to be pruned instantly when entering the UTXO set.
    public var isUnspendable: Bool {
        let size = binarySize
        return size > 0 && ops.first == .return || size > Script.maxScriptSize
        //(size() > 0 && *begin() == OP_RETURN) || (size() > MAX_SCRIPT_SIZE);
    }

    /// Whether this is a pay-to-script-hash output script (BIP16): `OP_HASH160 <20 bytes> OP_EQUAL`.
    public var isPayToScriptHash: Bool {
        if binarySize == RIPEMD160.Digest.byteCount + 3,
            ops.count == 3,
            ops[0] == .hash160,
            case .pushBytes(_) = ops[1],
            ops[2] == .equal
        {
            true
        } else {
            false
        }
    }

    /// BIP141
    public var isSegwit: Bool {
        // Bitcoin Core's WitnessVersionProgram: a witness program script is 4 to 42 bytes — the version
        // opcode, a length byte and a program of 2 to 40 bytes.
        if binarySize >= 4 && binarySize <= 42,
            ops.count == 2,
            case .pushBytes(_) = ops[1]
        {
            if case .constant(_) = ops[0] { true } else { ops[0] == .zero }
        } else {
            false
        }
    }

    /// The witness version and program of a segwit output script (BIP141), or `nil` for any other script.
    public var witnessVersionProgram: (version: Int, program: [UInt8])? {
        guard isSegwit else {
            return nil
        }
        return (witnessVersion, witnessProgram)
    }

    /// Whether this is a pay-to-witness-script-hash output script: segwit version 0 with a 32-byte program.
    public var isPayToWitnessScriptHash: Bool {
        witnessVersion == 0 && witnessProgram.count == SHA256.Digest.byteCount
    }

    /// BIP141
    var witnessProgram: [UInt8] {
        precondition(isSegwit)
        guard case .pushBytes(let data) = ops[1] else {
            preconditionFailure()
        }
        return data
    }

    /// BIP141
    var witnessVersion: Int {
        precondition(isSegwit)
        return if case .constant(let value) = ops[0] { Int(value) } else if ops[0] == .zero { 0 } else {
            preconditionFailure()
        }
    }

    // MARK: - Instance Methods

    // BIP62
    func checkPushOnly() throws(ScriptError) {
        guard isPushOnly else {
            throw ScriptError.nonPushOnlyScript
        }
    }

    /// Runs the script on its own, as part of spending an input of a transaction.
    ///
    /// To check whether a transaction can spend its previous outputs, which runs every script involved in the right
    /// order, use ``Transaction/verifyScripts(prevouts:config:)`` instead.
    ///
    /// - Parameters:
    ///   - config: The script verification rules to apply.
    ///   - tx: The transaction the script spends an input of, which signature and lock time checks refer to.
    ///   - input: The index of that input in `tx`.
    ///   - prevouts: The outputs `tx` spends, one per input, which segwit and taproot signature checks need.
    ///   - stack: The stack to start with.
    ///   - sigVersion: How the script is run: as a legacy script, a segwit v0 script or a tapscript (a leaf of
    ///     version `0xc0`).
    /// - Returns: The stack after the script runs.
    /// - Throws: ``ScriptError`` if the script fails, and ``ScriptError/prevoutsMismatch`` unless `tx` has an input
    ///   at `input` and `prevouts` is empty or holds one output per input.
    public func run(
        _ config: ScriptConfig = .standard, tx: Transaction = .init(ins: [.init(outpoint: .coinbase)], outs: []),
        input: Int = 0,
        prevouts: [TransactionOutput] = [], stack: [[UInt8]] = [], sigVersion: SigVersion = .base
    ) throws(ScriptError) -> [[UInt8]] {
        guard tx.ins.indices.contains(input), prevouts.isEmpty || prevouts.count == tx.ins.count else {
            throw .prevoutsMismatch
        }
        var runtime = ScriptRuntime(config, tx: tx, input: input, prevouts: prevouts)
        if sigVersion == .witnessV1 {
            let leafVersion = Transaction.Witness.taprootLeafTapscript
            try runtime.run(
                self, stack: stack, sigVersion: sigVersion, leafVersion: leafVersion,
                tapLeafHash: tapLeafHash(version: leafVersion, script: data.span))
        } else {
            try runtime.run(self, stack: stack, sigVersion: sigVersion)
        }
        return runtime.stack
    }

    // MARK: - Type Properties

    /// The script with no operations.
    public static let empty: Self = []

    /// Maximum number of public keys per multisig.
    static let maxMultisigPubkeys = 20

    /// Maximum number of non-push operations per script.
    static let maxOps = 201

    /// Maximum script length in bytes.
    static let maxScriptSize = 10_000

    /// BIP342
    static let maxStackElementSize = 520
    static let sigopBudgetBase = 50
    static let sigopBudgetDecrement = 50

    /// BIP342
    static let maxStackElements = 1_000

    // MARK: - Type Methods

    /// A pay-to-public-key output script: `<key> OP_CHECKSIG`.
    public static func payToPubkey(_ pubkey: PublicKey) -> Self {
        [.pushBytes(pubkey.data), .checkSig]
    }

    /// A pay-to-public-key-hash output script: `OP_DUP OP_HASH160 <key hash> OP_EQUALVERIFY OP_CHECKSIG`.
    ///
    /// It's also the script code for signing a pay-to-witness-public-key-hash input with the same key.
    public static func payToPubkeyHash(_ pubkey: PublicKey) -> Self {
        payToPubkeyHash([UInt8](Hash160.hash(data: pubkey.data)))
    }

    package static func payToPubkeyHash(_ hash: [UInt8]) -> Self {
        [.dup, .hash160, .pushBytes(hash), .equalVerify, .checkSig]
    }

    /// This is the script code for signing Pay-to-Witness-Public-Key-Hash inputs. It contains the same operations as a Pay-to-Public-Key-Hash output script but the signature version is bumped to Witness V0.
    package static func segwitPKHScriptCode(_ hash: Span<UInt8>) -> Self {
        precondition(hash.count == Hash160.Digest.byteCount)
        return [.dup, .hash160, .pushBytes([UInt8](hash.bytes)), .equalVerify, .checkSig]
    }

    package static func segwitPKHScriptCode(_ hash: [UInt8]) -> Self {
        segwitPKHScriptCode(hash.span)
    }

    /// A bare multisig output script: `threshold` of `keys` must sign.
    ///
    /// - Returns: `nil` unless there are at most 20 keys and `threshold` is between 0 and their number.
    public static func payToMultisig(_ threshold: Int, of keys: PublicKey...) -> Self? {
        payToMultisig(threshold, of: keys)
    }

    /// A bare multisig output script: `threshold` of `keys` must sign.
    ///
    /// - Returns: `nil` unless there are at most 20 keys and `threshold` is between 0 and their number.
    public static func payToMultisig(_ threshold: Int, of keys: [PublicKey]) -> Self? {
        guard keys.count <= maxMultisigPubkeys, threshold >= 0, threshold <= keys.count else { return nil }
        let keyOps = keys.map { key in
            Script.Operation.pushBytes(key.data)
        }
        return .init(
            [.encodeMinimally(threshold)] + keyOps + [.encodeMinimally(keys.count), .checkMultisig]
        )
    }

    /// A pay-to-script-hash output script (BIP16) for a redeem script: `OP_HASH160 <script hash> OP_EQUAL`.
    public static func payToScriptHash(_ redeem: Script) -> Self {
        payToScriptHash([UInt8](Hash160.hash(data: redeem.data)))
    }

    package static func payToScriptHash(_ hash: [UInt8]) -> Self {
        [.hash160, .pushBytes(hash), .equal]
    }

    /// A pay-to-witness-public-key-hash output script (BIP141): `OP_0 <key hash>`.
    ///
    /// Use a compressed key: segwit policy rejects spends with uncompressed ones.
    public static func payToWitnessPubkeyHash(_ pubkey: PublicKey) -> Self {
        payToWitnessPubkeyHash([UInt8](Hash160.hash(data: pubkey.data)))
    }

    package static func payToWitnessPubkeyHash(_ hash: [UInt8]) -> Self {
        [.zero, .pushBytes(hash)]
    }

    /// A pay-to-witness-script-hash output script (BIP141) for a witness script: `OP_0 <SHA-256 of the script>`.
    public static func payToWitnessScriptHash(_ witness: Script) -> Self {
        let hash = [UInt8](SHA256.hash(data: witness.data))
        return payToWitnessScriptHash(hash)
    }

    package static func payToWitnessScriptHash(_ hash: [UInt8]) -> Self {
        [.zero, .pushBytes(hash)]
    }

    /// A taproot output script for an internal key and an optional script tree (BIP341).
    ///
    /// Only the internal key's X coordinate counts, as BIP341 defines internal keys as x-only, so the key may have
    /// either parity.
    public static func payToTaproot(internalKey: PublicKey, script: TapscriptTree? = nil) -> Self {
        let outputKey = internalKey.taprootOutputKey(script)
        return payToTaproot(outputKey)
    }

    package static func payToTaproot(_ outputKey: PublicKey) -> Self {
        [.constant(1), .pushBytes(Array(outputKey.xOnlyData))]
    }

    /// A null data output script, `OP_RETURN <message>`, that carries a message and can't be spent.
    public static func dataCarrier(_ message: String) -> Self {
        let messageData = Array(message.utf8)
        precondition(messageData.count <= UInt32.max)
        return [
            .return,
            .encodeMinimally(messageData),
        ]
    }

    /// BIP141 witness commitment header tag
    static let witnessCommitmentTag: [UInt8] = [0xaa, 0x21, 0xa9, 0xed]

    /// BIP141 witness commitment script
    public static func witnessCommitment(witnessMerkleRoot: WitnessMerkleRoot, witnessReservedValue: Hash256) -> Script
    {
        // BIP141 Commitment Structure https://github.com/bitcoin/bips/blob/master/bip-0141.mediawiki#commitment-structure
        let witnessCommitmentHash = witnessMerkleRoot.commitment(witnessReservedValue: witnessReservedValue).data

        return Script([
            .return,
            .pushBytes(witnessCommitmentTag + witnessCommitmentHash),
        ])
    }

    /// Is this a BIP141 witness commitment script
    public var isWitnessCommitment: Bool {
        guard ops.count >= 2, ops[0] == .return, case .pushBytes(let data) = ops[1],
            data.count == Self.witnessCommitmentTag.count + SHA256d.Digest.byteCount,
            data.starts(with: Self.witnessCommitmentTag)
        else { return false }
        return true
    }
}

extension Script {
    /// The witness program of a pay-to-anchor output (BIP433): segwit version 1 with these 2 bytes.
    public static let anchorProgram: [UInt8] = [0x4e, 0x73]

    /// Whether this is a pay-to-anchor output script (BIP433): `OP_1 <0x4e73>`.
    public var isPayToAnchor: Bool {
        guard isSegwit, witnessVersion == 1 else { return false }
        return witnessProgram == Script.anchorProgram
    }
}

extension Script {
    /// Counts the number of signature operations in this script.
    ///
    /// Analog to Bitcoin Core's `GetSigOpCount(bool fAccurate)`.
    ///
    /// - Parameter accurate: If true, count multisig ops accurately when preceded by OP_1..OP_16; otherwise assume MAX_PUBKEYS_PER_MULTISIG.
    /// - Returns: Number of signature operations.
    public func sigopCount(accurate: Bool) -> Int {
        var n = 0
        var lastOpcode: Script.Operation? = nil
        for op in ops {
            switch op {
            case .checkSig, .checkSigVerify:
                n += 1
            case .checkMultisig, .checkMultisigVerify:
                if accurate, let lastOpcode {
                    if case .constant(let v) = lastOpcode, (1...16).contains(Int(v)) {
                        n += Int(v)
                    } else {
                        n += Script.maxMultisigPubkeys
                    }
                } else {
                    n += Script.maxMultisigPubkeys
                }
            default:
                break
            }
            lastOpcode = op
        }
        return n
    }

    /// If this is not P2SH, returns sigopCount(true). Otherwise, extracts the redeemScript from scriptSig's last push and returns its sigop count.
    ///
    /// `GetSigopCount(const CScript& scriptSig)` from Bitcoin Core: an input script with an operation other than a
    /// push, or that doesn't parse, counts 0, as does one with no pushes.
    public func sigopCount(inputScript scriptSig: Script) -> Int {
        guard isPayToScriptHash else {
            return sigopCount(accurate: true)
        }

        // This is a pay-to-script-hash scriptPubKey;
        // get the last item that the scriptSig pushes onto the stack:
        guard scriptSig.unparsable.isEmpty, scriptSig.ops.allSatisfy(\.isPush) else { return 0 }
        guard let redeemScript = scriptSig.ops.last?.pushedData else { return 0 }
        return (try? Script(redeemScript))?.sigopCount(accurate: true) ?? 0
    }
}

extension Script: ExpressibleByArrayLiteral {
    /// Creates a script from a list of operations.
    public init(arrayLiteral ops: Script.Operation...) {
        self.init(ops)
    }
}

extension Script {
    /// Creates a script from its serialization.
    ///
    /// Any script decodes: bytes that don't parse as operations, such as a push with less data than it announces,
    /// are kept in ``unparsable``, as Bitcoin Core keeps them, so ``serialized`` returns the same bytes.
    public init(_ bytes: some Collection<UInt8>) {
        do {
            try self.init(deserializing: bytes)
        } catch {
            // Parsing reads every byte, so it doesn't fail; were it to, keep the bytes as unparsable.
            self.init([])
            unparsable = Array(bytes)
        }
    }

    /// The script's serialization: its operations' bytes followed by its unparsable bytes.
    ///
    /// An operation with no encoding of its own is written as close to it as possible: a push with too much data
    /// for its opcode uses the smallest push opcode its data fits, as Bitcoin Core does, so it decodes as a
    /// different case. Any other such operation, like `.constant(17)`, is written as `OP_INVALIDOPCODE`, which
    /// fails the script as running the operation does.
    public var serialized: [UInt8] { data }
}

/// Binary codable extensions.
extension Script: BinaryCodable {
    package enum BinaryFormat {
        case prefixed
    }

    package init(parsing input: inout ParserSpan) throws {
        var ops = [Script.Operation]()
        // Any error from parsing the operation is suppressed and the bytes aren't read, this breaks the loop and saves the remaining bytes as unparsable data.
        while let op = try? Script.Operation(parsing: &input) {
            ops.append(op)
        }
        self.ops = ops
        unparsable = [UInt8](parsingRemainingBytes: &input)
    }

    package init(parsing input: inout ParserSpan, format: BinaryFormat?) throws {
        let upperBound: Int?
        if format == .prefixed {
            let size = try VarInt.count(parsing: &input)
            let range = try input.sliceRange(byteCount: size)
            try input.seek(toRange: range)
            upperBound = range.upperBound
        } else {
            upperBound = nil
        }

        try self.init(parsing: &input)

        if let upperBound {
            // decoder.resetLimit()
            try input.seek(toAbsoluteOffset: upperBound)
        }
    }

    package func countBytes(into counter: inout BinarySizeCounter, format: BinaryFormat?) {
        switch format {
        case .prefixed:
            counter.count(VarInt(binarySize))
            countBytes(into: &counter)
        default:
            for op in ops {
                counter.count(op)
            }
            counter.countSize(unparsable.count)
        }
    }

    package func encode(into out: inout OutputRawSpan, format: BinaryFormat?) throws {
        switch format {
        case .prefixed:
            try VarInt(binarySize).encode(into: &out)
            try encode(into: &out)
        default:
            for op in ops {
                try op.encode(into: &out)
            }
            out.append(contentsOf: unparsable)
        // Coming in Swift 6.5+
        // unparsable.withBytes { out.append(copying: $0) }
        }
    }
}
