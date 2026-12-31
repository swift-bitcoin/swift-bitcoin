import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBlockchain

/// Ports of Bitcoin Core's `src/test/validation_tests.cpp`.
struct BitcoinCoreValidationTests {
    // MARK: - block_subsidy_test / subsidy_limit_test

    private static func blockSubsidy(height: Int, subsidyHalvingInterval: Int) async throws -> Amount {
        let service = try await BlockchainService(params: .init(subsidyHalvingInterval: subsidyHalvingInterval))
        return await service.getBlockSubsidy(height)
    }

    private static func testBlockSubsidyHalvings(subsidyHalvingInterval: Int) async throws {
        let consensus = ConsensusParams(subsidyHalvingInterval: subsidyHalvingInterval)
        let maxHalvings = 64
        let initialSubsidy = Amount(satoshis: 50 * 100_000_000)

        var previousSubsidy = Amount(satoshis: initialSubsidy.satoshis * 2) // for height == 0
        #expect(previousSubsidy == Amount(satoshis: initialSubsidy.satoshis * 2))
        for halving in 0..<maxHalvings {
            let height = halving * subsidyHalvingInterval
            let subsidy = try await blockSubsidy(height: height, subsidyHalvingInterval: subsidyHalvingInterval)
            #expect(subsidy <= initialSubsidy)
            #expect(subsidy == Amount(satoshis: previousSubsidy.satoshis / 2))
            previousSubsidy = subsidy
        }
        #expect(
            try await blockSubsidy(
                height: maxHalvings * subsidyHalvingInterval, subsidyHalvingInterval: subsidyHalvingInterval) == 0)
        _ = consensus // keep construction parallel to Core's structure
    }

    @Test("block_subsidy_test")
    func blockSubsidyTest() async throws {
        // As in main
        try await Self.testBlockSubsidyHalvings(subsidyHalvingInterval: ConsensusParams.mainnet.subsidyHalvingInterval)
        // As in regtest
        try await Self.testBlockSubsidyHalvings(subsidyHalvingInterval: 150)
        // Just another interval
        try await Self.testBlockSubsidyHalvings(subsidyHalvingInterval: 1000)
    }

    @Test("subsidy_limit_test")
    func subsidyLimitTest() async throws {
        let params = ConsensusParams.mainnet
        let service = try await BlockchainService(params: params)
        var sum = Amount.zero
        var height = 0
        while height < 14_000_000 {
            let subsidy = await service.getBlockSubsidy(height)
            #expect(subsidy <= Amount(satoshis: 50 * 100_000_000))
            sum += Amount(satoshis: subsidy.satoshis * 1000)
            #expect(sum.satoshis >= 0) // MoneyRange equivalent (non-negative / within range)
            height += 1000
        }
        #expect(sum == Amount(satoshis: 2_099_999_997_690_000))
    }

    // MARK: - signet_parse_tests

    @Test("signet_parse_tests")
    func signetParseTests() async throws {
        let challenge = Script([.constant(1)]) // OP_TRUE, as in Core (challenge "51")
        let params = ConsensusParams.signet(challenge: challenge)
        #expect(params.signetChallenge?.data == [0x51])
        let service = try await BlockchainService(params: params)

        // Core's "empty block is invalid" case is not representable here: this implementation
        // preconditions when the coinbase is missing, while Core returns an invalid result.

        // no witness commitment
        let noWitnessCoinbase = Transaction(
            version: .v1, locktime: .disabled,
            ins: [.init(outpoint: .coinbase, sequence: .final, script: .empty)],
            outs: [.init(value: 0, script: .empty)])
        var block = Block(
            version: 1,
            previous: BlockHash(TransactionIdentifier(displayHex: String(repeating: "11", count: 32))!.hash),
            merkleRoot: .zero,
            time: .init(timeIntervalSince1970: 0), compactTarget: 0x1d00_ffff, nonce: 0,
            txs: [noWitnessCoinbase, noWitnessCoinbase])! // Add dummy tx to exercise merkle root code
        await #expect(throws: BlockchainError.signetBlockMissingWitnessCommitment) {
            _ = try await service.createSignetTransactions(block: block, challenge: challenge)
        }
        await #expect(throws: BlockchainError.signetBlockMissingWitnessCommitment) {
            try await service.checkSignetBlockSolution(block, challenge: challenge)
        }

        // no header is treated valid
        var witnessCommitmentSection141: [UInt8] = [0xaa, 0x21, 0xa9, 0xed]
        witnessCommitmentSection141 += [UInt8](repeating: 0xff, count: 32)
        block.txs[0] = Transaction(
            version: .v1, locktime: .disabled,
            ins: [.init(outpoint: .coinbase, sequence: .final, script: .empty)],
            outs: [.init(value: 0, script: .init([.return, .pushBytes(witnessCommitmentSection141)]))])
        _ = try await service.createSignetTransactions(block: block, challenge: challenge)
        try await service.checkSignetBlockSolution(block, challenge: challenge)

        // no data after header, valid
        var witnessCommitmentSection325: [UInt8] = [0xec, 0xc7, 0xda, 0xa2]
        block.txs[0] = Transaction(
            version: .v1, locktime: .disabled,
            ins: [.init(outpoint: .coinbase, sequence: .final, script: .empty)],
            outs: [
                .init(
                    value: 0,
                    script: .init([
                        .return, .pushBytes(witnessCommitmentSection141), .pushBytes(witnessCommitmentSection325),
                    ]))
            ])
        _ = try await service.createSignetTransactions(block: block, challenge: challenge)
        try await service.checkSignetBlockSolution(block, challenge: challenge)

        // Premature end of data, invalid (Core: invalid; this impl reports missing witness encoding).
        witnessCommitmentSection325 += [0x01]
        witnessCommitmentSection325 += [0x51]
        block.txs[0] = Transaction(
            version: .v1, locktime: .disabled,
            ins: [.init(outpoint: .coinbase, sequence: .final, script: .empty)],
            outs: [
                .init(
                    value: 0,
                    script: .init([
                        .return, .pushBytes(witnessCommitmentSection141), .pushBytes(witnessCommitmentSection325),
                    ]))
            ])
        await #expect(throws: BlockchainError.invalidSignetSolutionWitness) {
            _ = try await service.createSignetTransactions(block: block, challenge: challenge)
        }
        await #expect(throws: BlockchainError.self) {
            try await service.checkSignetBlockSolution(block, challenge: challenge)
        }

        // has data, valid
        witnessCommitmentSection325 += [0x00]
        block.txs[0] = Transaction(
            version: .v1, locktime: .disabled,
            ins: [.init(outpoint: .coinbase, sequence: .final, script: .empty)],
            outs: [
                .init(
                    value: 0,
                    script: .init([
                        .return, .pushBytes(witnessCommitmentSection141), .pushBytes(witnessCommitmentSection325),
                    ]))
            ])
        _ = try await service.createSignetTransactions(block: block, challenge: challenge)
        try await service.checkSignetBlockSolution(block, challenge: challenge)

        // Extraneous data, invalid
        witnessCommitmentSection325 += [0x00]
        block.txs[0] = Transaction(
            version: .v1, locktime: .disabled,
            ins: [.init(outpoint: .coinbase, sequence: .final, script: .empty)],
            outs: [
                .init(
                    value: 0,
                    script: .init([
                        .return, .pushBytes(witnessCommitmentSection141), .pushBytes(witnessCommitmentSection325),
                    ]))
            ])
        await #expect(throws: BlockchainError.extraneousSignetSolutionData) {
            _ = try await service.createSignetTransactions(block: block, challenge: challenge)
        }
        await #expect(throws: BlockchainError.extraneousSignetSolutionData) {
            try await service.checkSignetBlockSolution(block, challenge: challenge)
        }
    }
}
