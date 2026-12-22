import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinWallet

struct TxTests {
    @Test("Deserialization")
    func deserialization() throws {
        let url = try #require(
            Bundle.module.url(forResource: "mainnet-transactions", withExtension: "json", subdirectory: "data"))
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()

        // New Foundation on Linux now supports JSON5
        decoder.allowsJSON5 = true

        let TxInfoItems = try decoder.decode([TxInfo].self, from: data)
        for txInfo in TxInfoItems {
            guard
                let expectedTransactionData = [UInt8](hex: txInfo.hex),
                let tx = try? Transaction(expectedTransactionData)
            else {
                Issue.record("Transaction data could not be decoded.")
                continue
            }

            #expect(tx.data == expectedTransactionData)

            let expectedVersion = txInfo.version
            #expect(tx.version.versionValue == expectedVersion)

            let expectedLocktime = txInfo.locktime
            #expect(tx.locktime.locktimeValue == expectedLocktime)

            guard let expectedID = TransactionIdentifier(displayHex: txInfo.txid) /* [UInt8](hex: txInfo.txid) */,
                let expectedWitnessID = WitnessTransactionIdentifier(
                    displayHex: txInfo.hash) /* [UInt8](hex: txInfo.hash) */
            else {
                Issue.record("Transaction ID data could not be decoded.")
                continue
            }
            #expect(tx.id == expectedID)
            #expect(tx.witnessID == expectedWitnessID)

            let expectedSize = txInfo.size
            #expect(tx.binarySize == expectedSize)

            let expectedWeight = txInfo.weight
            #expect(tx.weight == expectedWeight)

            // Bitcoin Core's `getrawtransaction` computes the virtual size as `ceil(weight / witness_scale_factor)`.
            let expectedVsize = txInfo.vsize
            #expect((tx.weight + 3) / 4 == expectedVsize)

            let expectedInputCount = txInfo.vin.count
            let expectedOutputCount = txInfo.vout.count
            #expect(tx.ins.count == expectedInputCount)
            #expect(tx.outs.count == expectedOutputCount)

            for i in txInfo.vin.indices {
                let vinData = txInfo.vin[i]
                let input = tx.ins[i]

                let expectedSequence = vinData.sequence
                #expect(input.sequence.sequenceValue == expectedSequence)

                if let coinbase = vinData.coinbase {
                    guard let expectedCoinbase = [UInt8](hex: coinbase) else {
                        Issue.record("Transaction input \(i) coinbase data could not be decoded.")
                        continue
                    }

                    let expectedOutpoint = Outpoint.coinbase
                    #expect(input.outpoint == expectedOutpoint)

                    let expectedScript = try Script(expectedCoinbase)
                    #expect(input.script == expectedScript)
                } else if let txid = vinData.txid, let expectedOutput = vinData.vout, let scriptSig = vinData.scriptSig,
                    let expectedScriptData = [UInt8](hex: scriptSig.hex)
                {
                    guard let expectedTx = TransactionIdentifier(displayHex: txid) else {
                        Issue.record("Transaction input \(i) transaction ID data could not be decoded.")
                        continue
                    }

                    //let expectedTx = Data(expectedTxByteSwapped.reversed())
                    #expect(input.outpoint.txID == expectedTx)
                    #expect(input.outpoint.out == expectedOutput)
                    let expectedScript = try Script(expectedScriptData)
                    #expect(input.script == expectedScript)
                    // Bitcoin Core annotates the sighash type of strictly-encoded signatures in scriptSigs, i.e. `…[ALL]`.
                    #expect(expectedScript.asm(.base, attemptSighashDecode: true) == scriptSig.asm)

                    if let witness = vinData.txinwitness {
                        let expectedWitnessData = witness.compactMap { [UInt8](hex: $0) }
                        let expectedWitness = Transaction.Witness(expectedWitnessData)
                        #expect(input.witness == expectedWitness)
                    }
                } else {
                    Issue.record("Transaction input \(i) data could not be decoded.")
                    continue
                }
            }
            for i in txInfo.vout.indices {
                let voutData = txInfo.vout[i]
                let out = tx.outs[i]

                let expectedValue = voutData.value
                #expect(Double(out.value.satoshis) / Double(Amount.satoshisPerBitcoin) == expectedValue)

                guard let expectedScriptData = [UInt8](hex: voutData.scriptPubKey.hex) else {
                    Issue.record("Transaction out \(i) script data could not be decoded.")
                    continue
                }
                let expectedScript = try Script(expectedScriptData)
                #expect(out.script == expectedScript)

                // Bitcoin Core does not attempt sighash decoding on scriptPubKeys.
                #expect(expectedScript.asm(.base) == voutData.scriptPubKey.asm)

                // Output type parity with Bitcoin Core's `Solver()`.
                let (expectedType, solutions) = expectedScript.solveOutputType()
                #expect(coreTypeName(expectedType) == voutData.scriptPubKey.type.rawValue)

                // Address parity with Bitcoin Core's `ExtractDestination()`.
                #expect(
                    coreAddress(type: expectedType, solutions: solutions) == voutData.scriptPubKey.address)

                // Descriptor parity with Bitcoin Core's `InferDescriptor()`.
                #expect(
                    Descriptor(expectedScript, network: .mainnet).description == voutData.scriptPubKey.desc)

                // Output index.
                #expect(voutData.n == i)
            }
        }
    }
}

/// Output type names as returned by Bitcoin Core's `getrawtransaction` (`GetTxnOutputType`).
private func coreTypeName(_ type: OutputType) -> String {
    switch type {
    case .nonStandard: "nonstandard"
    case .pubkey: "pubkey"
    case .pubkeyHash: "pubkeyhash"
    case .scriptHash: "scripthash"
    case .multisig: "multisig"
    case .nullData: "nulldata"
    case .anchor: "anchor"
    case .witnessV0KeyHash: "witness_v0_keyhash"
    case .witnessV0ScriptHash: "witness_v0_scripthash"
    case .witnessV1Taproot: "witness_v1_taproot"
    case .witnessUnknown: "witness_unknown"
    }
}

/// The address Bitcoin Core reports for an output (`ExtractDestination` + `EncodeDestination`). Core omits
/// the field for pay-to-pubkey outputs and outputs with no extractable destination.
private func coreAddress(type: OutputType, solutions: [[UInt8]]) -> String? {
    switch type {
    case .scriptHash:
        LegacyAddress(hash: solutions[0], isScript: true, mainnet: true).description
    case .witnessV0KeyHash:
        try? SegwitAddressEncoder(hrp: "bc", version: 0).encode(solutions[0])
    case .witnessV1Taproot:
        try? SegwitAddressEncoder(hrp: "bc", version: 1).encode(solutions[0])
    default:
        nil
    }
}
