import BitcoinCrypto
import Foundation

/// Segregated Witness Address encoder/decoder
struct SegwitAddressEncoder {
    let hrp: String
    let version: Int

    enum Error: LocalizedError {
        case bitsConversionFailed,
            encodingCheckFailed

        var errorDescription: String {
            switch self {
            case .bitsConversionFailed:
                "Failed to perform bits conversion"
            case .encodingCheckFailed:
                "Failed to check result after encoding"
            }
        }
    }

    /// Encode segwit address
    func encode(_ program: [UInt8]) throws -> String {
        var enc: [UInt8] = [UInt8(version)]
        guard let conv = convertBits(from: 8, to: 5, pad: true, idata: program) else {
            throw Error.bitsConversionFailed
        }
        enc.append(contentsOf: conv)
        guard
            let result = try? Bech32.encode(
                humanReadablePart: hrp, values: enc, variant: version > 0 ? .bech32m : .bech32)
        else {
            throw Error.encodingCheckFailed
        }
        guard (try? SegwitAddressDecoder(hrp: hrp).decode(result)) != nil else {
            throw Error.encodingCheckFailed
        }
        return result
    }
}

struct SegwitAddressDecoder {
    enum Error: LocalizedError {
        case bitsConversionFailed
        case
            hrpMismatch(String, String)
        case
            checksumSizeTooLow
        case
            dataSizeMismatch(Int)
        case
            segwitVersionNotSupported(UInt8)
        case
            segwitV0ProgramSizeMismatch(Int)
        case
            invalidBech32Variant(Bech32.Variant)

        var errorDescription: String {
            switch self {
            case .bitsConversionFailed:
                "Failed to perform bits conversion"
            case .checksumSizeTooLow:
                "Checksum size is too low"
            case .dataSizeMismatch(let size):
                "Program size \(size) does not meet required range 2...40"
            case .hrpMismatch(let got, let expected):
                "Human-readable-part \"\(got)\" does not match requested \"\(expected)\""
            case .segwitV0ProgramSizeMismatch(let size):
                "Segwit program size \(size) does not meet version 0 requirments"
            case .segwitVersionNotSupported(let version):
                "Segwit version \(version) is not supported by this decoder"
            case .invalidBech32Variant(let variant):
                "The variant \(variant.description) is invalid for the decoded witness version."
            }
        }
    }

    let hrp: String

    /// Decode segwit address
    func decode(_ addr: String) throws -> (version: Int, program: [UInt8]) {
        let decoded = try Bech32.decode(addr)
        guard decoded.humanReadablePart == hrp else {
            throw Error.hrpMismatch(decoded.humanReadablePart, hrp)
        }
        guard !decoded.values.isEmpty else {
            throw Error.checksumSizeTooLow
        }
        guard let conv = convertBits(from: 5, to: 8, pad: false, idata: Array(decoded.values.dropFirst())) else {
            throw Error.bitsConversionFailed
        }
        guard conv.count >= 2 && conv.count <= 40 else {
            throw Error.dataSizeMismatch(conv.count)
        }
        let segwitVersion = decoded.values[0]
        guard segwitVersion <= 16 else {
            throw Error.segwitVersionNotSupported(segwitVersion)
        }
        if segwitVersion == 0 && conv.count != 20 && conv.count != 32 {
            throw Error.segwitV0ProgramSizeMismatch(conv.count)
        }
        guard
            segwitVersion == 0 && decoded.variant == .bech32
                || (segwitVersion > 0 && decoded.variant == .bech32m)
        else {
            throw Error.invalidBech32Variant(decoded.variant)
        }
        return (Int(segwitVersion), conv)
    }
}

/// Convert from one power-of-2 number base to another
private func convertBits(from: Int, to: Int, pad: Bool, idata: [UInt8]) -> [UInt8]? {
    var acc: Int = 0
    var bits: Int = 0
    let maxv: Int = (1 << to) - 1
    let maxAcc: Int = (1 << (from + to - 1)) - 1
    var odata: [UInt8] = []
    for ibyte in idata {
        acc = ((acc << from) | Int(ibyte)) & maxAcc
        bits += from
        while bits >= to {
            bits -= to
            odata.append(UInt8((acc >> bits) & maxv))
        }
    }
    if pad {
        if bits != 0 {
            odata.append(UInt8((acc << (to - bits)) & maxv))
        }
    } else if bits >= from || ((acc << (to - bits)) & maxv) != 0 {
        return nil
    }
    return odata
}
