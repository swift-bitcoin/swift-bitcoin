package import protocol BitcoinCrypto.BinaryEncodable
package import struct BitcoinCrypto.BinarySizeCounter

/// What a signature for a taproot script path spend commits to beyond a key path one: the tapscript message
/// extension (BIP342).
public struct TapscriptExtension: Equatable, Sendable {
    /// Creates the extension for a signature in a tapscript.
    ///
    /// - Parameters:
    ///   - tapLeafHash: The 32-byte hash of the leaf whose script holds the signature check.
    ///   - codeSeparatorPosition: The position of the last `OP_CODESEPARATOR` run before the signature check,
    ///     counting every operation from 0, or `nil` if none ran.
    /// - Returns: `nil` unless `tapLeafHash` has 32 bytes and `codeSeparatorPosition` fits 32 bits.
    public init?(tapLeafHash: some Collection<UInt8>, codeSeparatorPosition: Int? = nil) {
        guard tapLeafHash.count == 32 else { return nil }
        let position = codeSeparatorPosition ?? Int(UInt32.max)
        guard (0...Int(UInt32.max)).contains(position) else { return nil }
        self.init(tapLeafHash: Array(tapLeafHash), keyVersion: 0, codesepPos: UInt32(position))
    }

    package init(tapLeafHash: Span<UInt8>, keyVersion: UInt8 = 0, codesepPos: UInt32 = 0xffff_ffff) {
        self.tapLeafHash = [UInt8](tapLeafHash.bytes)
        self.keyVersion = keyVersion
        self.codesepPos = codesepPos
    }

    package init(tapLeafHash: [UInt8], keyVersion: UInt8 = 0, codesepPos: UInt32 = 0xffff_ffff) {
        self.init(tapLeafHash: tapLeafHash.span, keyVersion: keyVersion, codesepPos: codesepPos)
    }

    // We define the tapscript message extension ext to BIP341 Common Signature Message, indicated by ext_flag = 1:
    let tapLeafHash: [UInt8] // tapleaf_hash (32): the tapleaf hash as defined in BIP341

    // key_version (1): a constant value 0x00 representing the current version of public keys in the tapscript signature opcode execution.
    let keyVersion: UInt8

    // codesep_pos (4): the opcode position of the last executed OP_CODESEPARATOR before the currently executed signature opcode, with the value in little endian (or 0xffffffff if none executed). The first opcode in a script has a position of 0. A multi-byte push opcode is counted as one opcode, regardless of the size of data being pushed. Opcodes in parsed but unexecuted branches count towards this value as well
    let codesepPos: UInt32
}

extension TapscriptExtension: BinaryEncodable {
    /// Records the size which is always 37 bytes.
    package func countBytes(into counter: inout BitcoinCrypto.BinarySizeCounter, format: Never?) {
        counter.countSize(tapLeafHash.count)
        counter.countSize(1)
        counter.count(UInt32.self)
    }

    package func encode(into out: inout OutputRawSpan, format: Never?) throws {
        out.append(contentsOf: tapLeafHash)
        out.append(keyVersion)
        out.append(codesepPos, as: UInt32.self, .littleEndian)
    }
}
