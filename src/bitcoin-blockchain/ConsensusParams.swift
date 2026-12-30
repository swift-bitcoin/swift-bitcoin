import Crypto

public import struct BitcoinBase.Amount
public import struct BitcoinBase.Block
public import struct BitcoinBase.BlockHash
public import struct BitcoinBase.Chainwork
public import struct BitcoinBase.Hash256
public import struct BitcoinBase.Script
public import struct BitcoinBase.ScriptConfig
public import struct BitcoinBase.Target
public import struct BitcoinBase.Transaction
public import struct BitcoinCrypto.PublicKey
public import struct BitcoinCrypto.SHA256d // Internal

/// The consensus rules of a Bitcoin network: proof of work, subsidy, genesis block and soft fork activation heights.
///
/// Use one of the presets, ``mainnet``, ``testnet``, ``regtest`` or ``signet(challenge:)``, to create a
/// ``BlockchainService``.
public struct ConsensusParams: Sendable {
    package struct ChainData: Sendable {
        package init(time: Int = 0, txCount: Int = 0, txRate: Double = 0) {
            self.time = time
            self.txCount = txCount
            self.txRate = txRate
        }

        package let time: Int
        package let txCount: Int
        package let txRate: Double
    }

    package init(
        chain: String = "mainnet",
        magicBytes: UInt32 = 0xd9b4_bef9, // Sent/stored as little endian `[0xf9, 0xbe, 0xb4, 0xd9]`
        powLimit: InlineArray<32, UInt8> = [
            0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
            0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
        ],
        powTargetTimespan: Int = 14 * 24 * 60 * 60, // two weeks
        powTargetSpacing: Int = 10 * 60,
        powAllowMinDifficultyBlocks: Bool = false,
        powNoRetargeting: Bool = false,
        preventBlockStorms: Bool = false,
        blockSubsidy: Amount = 5_000_000_000,
        genesisMessage: String = "The Times 03/Jan/2009 Chancellor on brink of second bailout for banks",
        genesisScript: Script = [.pushBytes(PublicKey.satoshi.x963Representation), .checkSig],
        genesisReward: Amount = 5_000_000_000,
        genesisBlockTime: Int = 1_231_006_505,
        genesisBlockNonce: UInt32 = 2_083_236_893,
        genesisBlockTarget: UInt32 = 0x1d00_ffff,
        assumeValid: BlockHash? = BlockHash(
            Hash256([
                0x77, 0x6d, 0xed, 0xa3, 0xad, 0x42, 0x97, 0xde, 0x9e, 0xf8, 0x11, 0x08, 0x79, 0xd2, 0x66, 0x2e, 0xe8,
                0x20, 0x11, 0xdd, 0x58, 0xb6, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
            ])), // 00000000000000000001b658dd1120e82e66d2790811f89ede9742ada3ed6d77; Height 886157
        minChainwork: InlineArray<32, UInt8> = /*.init(repeating: 0, count: 32), */ [
            0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x88, 0xe1, 0x86, 0xb7, 0x0e, 0x08, 0x62, 0xc1, 0x93, 0xec, 0x44, 0xd6,
        ],
        /// Data from RPC: getchaintxstats 4096 000000000000000000011c5890365bdbe5d25b97ce0057589acaef4f1a57263f
        chainData: ChainData = .init(time: 1_723_649_144, txCount: 1_059_312_821, txRate: 6.721086701157182),
        coinbaseMaturity: Int = Block.coinbaseMaturity,
        subsidyHalvingInterval: Int = 210_000,
        heightInCoinbaseHeight: Int = 227931,
        cltvHeight: Int = 388381,
        strictDERSignatureHeight: Int = 363725,
        csvHeight: Int = 419328,
        segwitHeight: Int = 481824,
        scriptConfigExceptions: [BlockHash: ScriptConfig] = [
            BlockHash(
                Hash256([
                    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0xdc, 0x75, 0x6e, 0xeb, 0xf4, 0xf4, 0x97, 0x23, 0xed,
                    0x8d, 0x30, 0xcc, 0x28, 0xa5, 0xf1, 0x08, 0xeb, 0x94, 0xb1, 0xba, 0x88, 0xac, 0x4f, 0x9c, 0x22,
                ])): [], // BIP16 exception
            BlockHash(
                Hash256([
                    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0f, 0x14, 0xc3, 0x5b, 0x2d, 0x84, 0x1e,
                    0x98, 0x6a, 0xb5, 0x44, 0x1d, 0xe8, 0xc5, 0x85, 0xd5, 0xff, 0xe5, 0x5e, 0xa1, 0xe3, 0x95, 0xad,
                ])): [.payToScriptHash, .witness], // Taproot exception
        ],
        signetChallenge: Script? = nil
    ) {
        precondition(minChainwork.count == 32)
        self.chain = chain
        self.magicBytes = magicBytes
        guard let powLimit = Target(bigEndianBytes: powLimit) else {
            preconditionFailure("powLimit must be 32 big-endian bytes and nonzero")
        }
        self.powLimit = powLimit
        self.powTargetTimespan = powTargetTimespan
        self.powTargetSpacing = powTargetSpacing
        self.powAllowMinDifficultyBlocks = powAllowMinDifficultyBlocks
        self.powNoRetargeting = powNoRetargeting
        self.preventBlockStorms = preventBlockStorms
        self.blockSubsidy = blockSubsidy
        self.genesisMessage = genesisMessage
        self.genesisScript = genesisScript
        self.genesisReward = genesisReward
        self.genesisBlockTime = genesisBlockTime
        self.genesisBlockNonce = genesisBlockNonce
        self.genesisBlockTarget = genesisBlockTarget
        self.assumeValid = if let assumeValid { .init(assumeValid) } else { nil }
        self.minChainwork = Chainwork(bigEndianBytes: minChainwork)
        self.chainData = chainData
        self.subsidyHalvingInterval = subsidyHalvingInterval
        self.coinbaseMaturity = coinbaseMaturity
        self.heightInCoinbaseHeight = heightInCoinbaseHeight
        self.cltvHeight = cltvHeight
        self.strictDERSignatureHeight = strictDERSignatureHeight
        self.csvHeight = csvHeight
        self.segwitHeight = segwitHeight
        self.scriptConfigExceptions = scriptConfigExceptions
        self.signetChallenge = signetChallenge
    }

    /// The chain's name: `mainnet`, `testnet4`, `signet` or `regtest`.
    public let chain: String

    /// The network magic, which starts every peer-to-peer message and every record in the block files, as a
    /// little-endian integer.
    public let magicBytes: UInt32

    /// The easiest target a block may have.
    public let powLimit: Target

    /// The time, in seconds, that a difficulty adjustment interval should take: two weeks on mainnet.
    public let powTargetTimespan: Int

    /// The time, in seconds, that a block should take: 10 minutes.
    public let powTargetSpacing: Int

    /// Whether a block may have the easiest target when it comes more than 20 minutes after its parent, as on testnet.
    public let powAllowMinDifficultyBlocks: Bool

    /// Whether the difficulty never adjusts, as on regtest.
    public let powNoRetargeting: Bool

    /// BIP94 rule 2 and 3. Testnet 4's "Block Storm" fix and "Time Warp Attack" mitigation.
    ///
    /// This is a new rule to address block storms caused by the testnet 20-minute exception.
    ///
    public let preventBlockStorms: Bool

    /// The initial block subsidy: 5 billion satoshis, or 50 bitcoins.
    public package(set) var blockSubsidy = Amount(5_000_000_000)

    /// The message in the genesis block's coinbase input.
    public let genesisMessage: String

    /// The genesis block's coinbase output script.
    public let genesisScript: Script

    /// The genesis block's coinbase output amount.
    public let genesisReward: Amount

    /// The genesis block's time, in seconds since 1970.
    public let genesisBlockTime: Int

    /// The genesis block's nonce.
    ///
    /// Stored in 32 bits, as the header field does: mainnet's is beyond 32-bit `Int`'s range.
    public let genesisBlockNonce: UInt32

    /// The genesis block's target, in compact form.
    public let genesisBlockTarget: UInt32

    /// A block whose ancestors' scripts are assumed valid and not verified, or `nil` to verify every script.
    public let assumeValid: BlockHash?

    /// The least total work a chain needs to be considered synchronized; while syncing, headers of a chain with
    /// less work aren't trusted.
    public package(set) var minChainwork: Chainwork
    let chainData: ChainData

    /// The number of blocks needed to be mined until a coinbase output may be spent. Defaults to 100.
    public let coinbaseMaturity: Int

    /// The number of blocks after which the block subsidy halves: 210,000 on mainnet.
    public let subsidyHalvingInterval: Int
    // consensus.nRuleChangeActivationThreshold = 108; // 75% for testchains
    // consensus.nMinerConfirmationWindow = 144; // Faster than normal for regtest (144 instead of 2016)

    /// BIP34 Height in Coinbase
    public let heightInCoinbaseHeight: Int

    /// BIP65 `OP_CHECKLOCKTIMEVERIFY`
    public let cltvHeight: Int

    /// BIP66 Strict DER signatures
    public let strictDERSignatureHeight: Int

    /// BIP68 Relative lock-time, BIP112 `CHECKSEQUENCEVERIFY`, BIP113 Median time-past
    public let csvHeight: Int

    /// BIP141 Segregated Witness, BIP143, BIP147 `NULLDUMMY`
    public let segwitHeight: Int

    /// Hashes of blocks that
    ///  - are known to be consensus valid, and
    ///  - buried in the chain, and
    ///  - fail if the default script verify flags are applied.
    ///
    /// Analog to `script_flag_exceptions` in Core
    public let scriptConfigExceptions: [BlockHash: ScriptConfig]

    /// The script that signs a signet block (BIP325), or `nil` when the chain isn't a signet.
    public package(set) var signetChallenge: Script?

    /// The number of blocks between difficulty adjustments: 2016 on mainnet.
    public var difficultyAdjustmentInterval: Int {
        powTargetTimespan / powTargetSpacing
    }

    package var genesisTxParams: Transaction.GenesisParams {
        .init(
            timestampMessage: genesisMessage,
            reward: genesisReward,
            outputScript: genesisScript
        )
    }

    /// The main Bitcoin network.
    public static let mainnet = Self()

    /// Testnet 4 (BIP94).
    public static let testnet = Self(
        chain: "testnet4",
        magicBytes: 0x283f_161c, // Sent/stored as little endian `[0x1c, 0x16, 0x3f, 0x28]`
        powAllowMinDifficultyBlocks: true,
        preventBlockStorms: true,
        genesisMessage: "03/May/2024 000000000000000000001ebd58c244970b3aa9d783bb001011fbe8ea8e98e00e",
        genesisScript: [
            Script.Operation.pushBytes(
                [
                    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
                    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
                    0x00,
                ]), .checkSig,
        ],
        genesisBlockTime: 1_714_777_860,
        genesisBlockNonce: 393_743_547,
        genesisBlockTarget: 0x1d00_ffff,

        // Always revert to nil so 1st block testnet test does not crash

        // [0x9b, 0x9d, 0x83, 0xac, 0x93, 0x0d, 0x66, 0x53, 0x4f, 0x89, 0x24, 0x75, 0x37, 0x76, 0xea, 0xb5, 0x84, 0xdb, 0xb0, 0xa3, 0x7f, 0x8e, 0xa5, 0x80, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
        assumeValid: nil,
        // 91000 000000000000000180a58e7fa3b0db84b5ea76377524894f53660d93ac839d9b
        // Use `xxd -revert -plain <<< '000000000000000180a58e7fa3b0db84b5ea76377524894f53660d93ac839d9b' | LC_ALL=C rev | tr -d '\n' | xxd -plain` to reverse.
        //
        // [0xf3, 0x89, 0x9a, 0x17, 0x43, 0xfa, 0xa9, 0x0a, 0xb4, 0x5c, 0x67, 0x25, 0xce, 0xff, 0xbc, 0xa6, 0x71, 0xb2, 0xd6, 0xf7, 0xf6, 0xbd, 0x8d, 0xf0, 0xd4, 0x3e, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
        // 0000000000003ed4f08dbdf6f7d6b271a6bcffce25675cb40aa9fa43179a89f3; height 72600

        minChainwork: [
            0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00, 0x03, 0x4a, 0x46, 0x90, 0xfe, 0x59, 0x2d, 0xc4, 0x9c, 0x7c,
        ], // 00000000000000000000000000000000000000000000034a4690fe592dc49c7c
        /// Data from RPC: getchaintxstats 4096 000000000000000180a58e7fa3b0db84b5ea76377524894f53660d93ac839d9b
        chainData: .init(time: 1_752_470_331, txCount: 11_414_302, txRate: 0.2842619757327476),
        heightInCoinbaseHeight: 1,
        cltvHeight: 1,
        strictDERSignatureHeight: 1,
        csvHeight: 1,
        segwitHeight: 1,
        scriptConfigExceptions: [:] // For testnet3 there would be one exception but this is testnet 4
    )

    /// The regression test network: trivial proof of work and every soft fork active from the start, for local
    /// testing.
    public static let regtest = Self(
        chain: "regtest",
        magicBytes: 0xdab5_bffa, // Sent/stored as little endian `[0xfa, 0xbf, 0xb5, 0xda]`
        powLimit: [
            0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
            0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
        ],
        powTargetTimespan: 24 * 60 * 60, // one day
        powAllowMinDifficultyBlocks: true,
        powNoRetargeting: true,

        // In Bitcoin Core there is a configuration option / command line parameter to set this to true on regtest (will mitigate timewarp attack).
        preventBlockStorms: false,
        genesisBlockTime: 1_296_688_602,
        genesisBlockNonce: 2,
        genesisBlockTarget: 0x207f_ffff,
        assumeValid: nil,
        minChainwork: .init(repeating: 0),
        chainData: .init(),
        subsidyHalvingInterval: 150,
        heightInCoinbaseHeight: 1,
        cltvHeight: 1,
        strictDERSignatureHeight: 1,
        csvHeight: 1,
        segwitHeight: 0,
        scriptConfigExceptions: [:]
    )

    /// A signet (BIP325): the default public signet, or a custom one whose blocks `challenge` signs.
    ///
    /// - Parameter challenge: The script that signs every block of a custom signet; `nil` for the default signet.
    public static func signet(challenge: Script? = nil) -> Self {
        let resolvedChallenge: Script
        let assumeValid: BlockHash?
        let minChainwork: InlineArray<32, UInt8>
        let chainData: ChainData

        if let challenge {
            resolvedChallenge = challenge
            assumeValid = nil
            minChainwork = .init(repeating: 0)
            // m_assumed_blockchain_size = 0;
            // m_assumed_chain_state_size = 0;
            chainData = .init()
        } else {
            // bin = "512103ad5e0edad18cb1f0fc0d28a3d4f1f3e445640337489abb10404f2d1e086be430210359ef5021964fe22d6f8e05b2463c9540ce96883fe3b278760f048f5189f2e6c452ae"_hex_v_u8;
            resolvedChallenge = try! Script(
                [
                    0x51, 0x21, 0x03, 0xad, 0x5e, 0x0e, 0xda, 0xd1, 0x8c, 0xb1, 0xf0, 0xfc, 0x0d, 0x28, 0xa3, 0xd4,
                    0xf1, 0xf3, 0xe4, 0x45, 0x64, 0x03, 0x37, 0x48, 0x9a, 0xbb, 0x10, 0x40, 0x4f, 0x2d, 0x1e, 0x08,
                    0x6b, 0xe4, 0x30, 0x21, 0x03, 0x59, 0xef, 0x50, 0x21, 0x96, 0x4f, 0xe2, 0x2d, 0x6f, 0x8e, 0x05,
                    0xb2, 0x46, 0x3c, 0x95, 0x40, 0xce, 0x96, 0x88, 0x3f, 0xe3, 0xb2, 0x78, 0x76, 0x0f, 0x04, 0x8f,
                    0x51, 0x89, 0xf2, 0xe6, 0xc4, 0x52, 0xae,
                ])

            // TODO-032: Define DNS seeds for all networks
            // vFixedSeeds = std::vector<uint8_t>(std::begin(chainparams_seed_signet), std::end(chainparams_seed_signet));
            // vSeeds.emplace_back("seed.signet.bitcoin.sprovoost.nl.");
            // vSeeds.emplace_back("seed.signet.achownodes.xyz."); // Ava Chow, only supports x1, x5, x9, x49, x809, x849, xd, x400, x404, x408, x448, xc08, xc48, x40c

            // consensus.defaultAssumeValid = uint256{"00000008414aab61092ef93f1aacc54cf9e9f16af29ddad493b908a01ff5c329"}; // 293175
            assumeValid = BlockHash(
                Hash256([
                    0x29, 0xc3, 0xf5, 0x1f, 0xa0, 0x08, 0xb9, 0x93, 0xd4, 0xda, 0x9d, 0xf2, 0x6a, 0xf1, 0xe9, 0xf9,
                    0x4c, 0xc5, 0xac, 0x1a, 0x3f, 0xf9, 0x2e, 0x09, 0x61, 0xab, 0x4a, 0x41, 0x08, 0x00, 0x00, 0x00,
                ]))

            // consensus.nMinimumChainWork = uint256{"00000000000000000000000000000000000000000000000000000b463ea0a4b8"};
            minChainwork = [
                0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
                0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0b, 0x46, 0x3e, 0xa0, 0xa4, 0xb8,
            ]

            // TODO-033: Define assumed chain size and state for all networks
            // m_assumed_blockchain_size = 24;
            // m_assumed_chain_state_size = 4;

            // Data from RPC: getchaintxstats 4096 00000008414aab61092ef93f1aacc54cf9e9f16af29ddad493b908a01ff5c329
            chainData = .init(time: 1_772_055_248, txCount: 28_676_833, txRate: 0.06736623436338929)
        }

        // Message start (magic bytes) is defined as the first 4 bytes of the sha256d (Hash256) of the block script.
        // Default signet magic bytes: [0x06, 0x03, 0xcf, 0x40] or as a big endian literal: `0x40cf030a`.
        // var hasher = Hash256()
        //hasher.update(data: VarInt(resolvedChallenge.count).data)
        //hasher.update(data: resolvedChallenge)
        let hash = SHA256d.hash(data: resolvedChallenge.data(binaryFormat: .prefixed))
        let magicBytes = [UInt8](hash.prefix(4))

        let magicBytesValue =
            UInt32(magicBytes[3]) << 24 | UInt32(magicBytes[2]) << 16 | UInt32(magicBytes[1]) << 8
            | UInt32(magicBytes[0])

        return .init(
            chain: "signet",
            magicBytes: magicBytesValue,
            // consensus.powLimit = uint256{"00000377ae000000000000000000000000000000000000000000000000000000"};
            powLimit: [
                0x00, 0x00, 0x03, 0x77, 0xae, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
                0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
            ],
            powTargetTimespan: 14 * 24 * 60 * 60, // two weeks
            powTargetSpacing: 10 * 60,
            powAllowMinDifficultyBlocks: false,
            powNoRetargeting: false,

            // consensus.enforce_BIP94 = false;
            preventBlockStorms: false,

            //blockSubsidy: Amount,
            //genesisMessage: String,
            //genesisScript: Script,
            genesisReward: 5_000_000_000,
            genesisBlockTime: 1_598_918_400,
            genesisBlockNonce: 52_613_770,
            genesisBlockTarget: 0x1e03_77ae,
            assumeValid: assumeValid,
            minChainwork: minChainwork,
            chainData: chainData,
            //coinbaseMaturity: Int,
            subsidyHalvingInterval: 210_000,
            heightInCoinbaseHeight: 1,
            cltvHeight: 1,
            strictDERSignatureHeight: 1,
            csvHeight: 1,
            segwitHeight: 1,
            scriptConfigExceptions: [:],
            signetChallenge: resolvedChallenge
        )
    }

    package static let swiftTesting = Self( // Similar to regtest
        chain: "swift-testing",
        magicBytes: 0xdab5_bffa, // Sent/stored as little endian `[0xfa, 0xbf, 0xb5, 0xda]`
        powLimit: [
            0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
            0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
        ],
        powTargetTimespan: 24 * 60 * 60, // one day
        powAllowMinDifficultyBlocks: true,
        powNoRetargeting: true,
        genesisBlockTime: 1_296_688_602,
        genesisBlockNonce: 2,
        genesisBlockTarget: 0x207f_ffff,
        assumeValid: nil,
        minChainwork: .init(repeating: 0),
        chainData: .init(),
        coinbaseMaturity: 1,
        subsidyHalvingInterval: 150,
        heightInCoinbaseHeight: 1,
        cltvHeight: 1,
        strictDERSignatureHeight: 1,
        csvHeight: 1,
        segwitHeight: 0,
        scriptConfigExceptions: [:]
    )

    // TODO-034: Add testnet consensus parameters
}

extension PublicKey {
    /// The uncompressed key that the genesis block's coinbase output pays to.
    @usableFromInline static let satoshi = PublicKey(uncompressed: [
        0x04, 0x67, 0x8a, 0xfd, 0xb0, 0xfe, 0x55, 0x48, 0x27, 0x19, 0x67, 0xf1, 0xa6, 0x71, 0x30, 0xb7, 0x10, 0x5c,
        0xd6, 0xa8, 0x28, 0xe0, 0x39, 0x09, 0xa6, 0x79, 0x62, 0xe0, 0xea, 0x1f, 0x61, 0xde, 0xb6, 0x49, 0xf6, 0xbc,
        0x3f, 0x4c, 0xef, 0x38, 0xc4, 0xf3, 0x55, 0x04, 0xe5, 0x1e, 0xc1, 0x12, 0xde, 0x5c, 0x38, 0x4d, 0xf7, 0xba,
        0x0b, 0x8d, 0x57, 0x8a, 0x4c, 0x70, 0x2b, 0x6b, 0xf1, 0x1d, 0x5f,
    ])!
}
