import Foundation

struct TxInfo: Equatable, Decodable {
    let txid: String
    let hash: String
    let version: Int
    let size: Int
    let vsize: Int
    let weight: Int
    let locktime: Int
    let vin: [Input]
    let vout: [Output]
    let hex: String
    let blockhash: String?
    let confirmations: Int?
    let time: Date?
    let blocktime: Int?
}

extension TxInfo {
    struct Input: Equatable, Decodable {
        struct UnlockScript: Equatable, Decodable {
            let asm: String
            let hex: String
        }

        // Either coinbase (scriptsig)
        let coinbase: String?

        // Either scriptsig
        let scriptSig: UnlockScript?
        let txid: String?
        let vout: Int?

        let txinwitness: [String]?
        let sequence: Int
    }

    struct Output: Equatable, Decodable {
        struct LockScript: Equatable, Decodable {
            enum LockType: String, Equatable, Decodable {
                case nonStandard = "nonstandard"
                case
                    pubkey = "pubkey"
                case
                    pubkeyHash = "pubkeyhash"
                case
                    scriptHash = "scripthash"
                case
                    multisig = "multisig"
                case
                    nullData = "nulldata"
                case
                    witnessV0KeyHash = "witness_v0_keyhash"
                case
                    witnessV0ScriptHash = "witness_v0_scripthash"
                case
                    witnessV1TapRoot = "witness_v1_taproot"
                case
                    witnessUnknown = "witness_unknown"
                case
                    unknown
            }

            let asm: String
            let desc: String
            let hex: String
            let address: String?
            let type: LockType
        }

        let value: Double
        let n: Int
        let scriptPubKey: LockScript
    }
}
