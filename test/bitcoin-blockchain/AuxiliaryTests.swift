import BinaryParsing
import BitcoinBase
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinBlockchain

struct AuxiliaryTests {
    /// Testnet 4 chain, block 739 merkle root
    @Test func testBlock739() async throws {
        // 2886df6da12baca49f2016b66edf96f75524f3d53182dae1f4ec7c7b404cbab0
        let expected = [UInt8]([
            0x28, 0x86, 0xdf, 0x6d, 0xa1, 0x2b, 0xac, 0xa4, 0x9f, 0x20, 0x16, 0xb6, 0x6e, 0xdf, 0x96, 0xf7, 0x55, 0x24,
            0xf3, 0xd5, 0x31, 0x82, 0xda, 0xe1, 0xf4, 0xec, 0x7c, 0x7b, 0x40, 0x4c, 0xba, 0xb0,
        ])

        // 71d815f23b12a56ddfe20a6e91c8c5488ed01e26a58ae8049ba6c878b654c663
        let txID0 = [UInt8](
            [
                0x71, 0xd8, 0x15, 0xf2, 0x3b, 0x12, 0xa5, 0x6d, 0xdf, 0xe2, 0x0a, 0x6e, 0x91, 0xc8, 0xc5, 0x48, 0x8e,
                0xd0, 0x1e, 0x26, 0xa5, 0x8a, 0xe8, 0x04, 0x9b, 0xa6, 0xc8, 0x78, 0xb6, 0x54, 0xc6, 0x63,
            ].reversed())

        // 475ff67b2f2631c6b443635951d81127dcf21898f697d5f7c31e88df836ee756
        let txID1 = [UInt8](
            [
                0x47, 0x5f, 0xf6, 0x7b, 0x2f, 0x26, 0x31, 0xc6, 0xb4, 0x43, 0x63, 0x59, 0x51, 0xd8, 0x11, 0x27, 0xdc,
                0xf2, 0x18, 0x98, 0xf6, 0x97, 0xd5, 0xf7, 0xc3, 0x1e, 0x88, 0xdf, 0x83, 0x6e, 0xe7, 0x56,
            ].reversed())

        let merkleroot = [UInt8](calculateMerkleRoot([txID0, txID1]).reversed())
        print(merkleroot.hex)
        #expect(merkleroot == expected)
    }

    @Test func undoData() async throws {
        let coin = UnspentOutput(.init(value: 123), height: 4, isCoinbase: true)

        let coin2 = try UnspentOutput(coin.data)
        #expect(coin == coin2)

        let maybeCoin = UnspentOutput?.some(coin)
        let maybeCoin2 = try UnspentOutput(maybeCoin.data)
        #expect(maybeCoin == maybeCoin2)

        let maybeNotCoin = UnspentOutput?.none
        let maybeNotCoinData = maybeNotCoin.data
        let maybeNotCoin2: UnspentOutput? = try .init(maybeNotCoinData)
        #expect(maybeNotCoin == maybeNotCoin2)

        let coins = [
            coin,
            .init(.init(value: 456), height: 7, isCoinbase: false),
        ]
        let data = coins.data
        let coins2 = try data.withParserSpan { input in
            try [UnspentOutput?].init(parsing: &input)
        }
        #expect(coins == coins2)

        let maybeCoins = [
            nil,
            coin,
            .init(.init(value: 456), height: 7, isCoinbase: false),
        ]

        let maybeCoins2: [UnspentOutput?] = try .init(maybeCoins.data)

        #expect(maybeCoins == maybeCoins2)

        let undo = BlockUndo(spentCoins: coins)

        let undoData = undo.data
        let undo2: BlockUndo
        do {
            undo2 = try BlockUndo(undoData)
        } catch {
            Issue.record("Failed to decode block undo")
            return
        }
        #expect(undo == undo2)

        let undoWithNils = BlockUndo(spentCoins: maybeCoins)
        let undoWithNils2 = try BlockUndo(undoWithNils.data)
        #expect(undoWithNils == undoWithNils2)
    }
}
