import AsyncAlgorithms
import BitcoinBase
import BitcoinBlockchain
import BitcoinCrypto
import Foundation
import Testing

@testable import BitcoinTransport

struct NodeServiceTests: ~Copyable {
    var satoshiChain = BlockchainService?.none
    var satoshi = NodeService?.none
    var halPeer = PeerID?.none
    var satoshiOut = AsyncChannel<NetworkMessage>.Iterator?.none

    var halChain = BlockchainService?.none
    var hal = NodeService?.none
    var satoshiPeer = PeerID?.none
    var halOut = AsyncChannel<NetworkMessage>.Iterator?.none

    init() async throws {
        let satoshiChain = try await BlockchainService(
            config: .init(minRelayFeeRate: .init(satoshisPerKilovirtualByte: 2)))
        let pubkey = try #require(
            PublicKey(compressed: [
                0x03, 0x5a, 0xc9, 0xd1, 0x48, 0x78, 0x68, 0xec, 0xa6, 0x4e, 0x93, 0x2a, 0x06, 0xee, 0x8d, 0x6d, 0x2e,
                0x89, 0xd9, 0x86, 0x59, 0xdb, 0x7f, 0x24, 0x74, 0x10, 0xd3, 0xe7, 0x9f, 0x88, 0xf8, 0xd0, 0x05,
            ])) // Testnet p2pkh address  miueyHbQ33FDcjCYZpVJdC7VBbaVQzAUg5
        try await satoshiChain.generateBlock(to: .payToPubkeyHash(pubkey))

        self.satoshiChain = satoshiChain
        let satoshi = await NodeService(
            blockchain: satoshiChain,
            config: .init(network: .regtest))
        self.satoshi = satoshi
        let halPeer = await satoshi.addPeer()
        self.halPeer = halPeer
        satoshiOut = await satoshi.channel(for: halPeer).makeAsyncIterator()

        let halChain = try await BlockchainService(
            config: .init(minRelayFeeRate: .init(satoshisPerKilovirtualByte: 3)))
        self.halChain = halChain
        let hal = await NodeService(
            blockchain: halChain,
            config: .init(network: .regtest))
        self.hal = hal
        let satoshiPeer = await hal.addPeer(incoming: false)
        self.satoshiPeer = satoshiPeer
        halOut = await hal.channel(for: satoshiPeer).makeAsyncIterator()
    }

    deinit {
        if let halPeer, let satoshi {
            Task {
                await satoshi.removePeer(halPeer)
            }
        }
        if satoshi != nil, let satoshiChain {
            Task {
                // self.satoshi = nil
                await satoshiChain.shutdown()
            }
        }
        if let satoshiPeer, let hal {
            Task {
                await hal.removePeer(satoshiPeer)
            }
        }
        if hal != nil, let halChain {
            Task {
                // self.hal = nil
                await halChain.shutdown()
            }
        }
    }

    /// Tests handshake and extended post-handshake exchange.
    ///
    /// Hal's node (initiating):
    ///
    ///     -> version
    ///     -> wtxidrelay
    ///     -> sendaddrv2
    ///     <- version
    ///     <- wtxidrelay
    ///     <- sendaddrv2
    ///     <- verack
    ///     -> verack
    ///     -> sendcmpct
    ///     -> ping
    ///     -> feefilter
    ///     <- sendcmpct
    ///     <- ping
    ///     -> pong
    ///     <- feefilter
    ///     <- pong
    ///
    /// Satoshi's node (recipient):
    ///
    ///     <- version
    ///     <- wtxidrelay
    ///     <- sendaddrv2
    ///     -> version
    ///     -> wtxidrelay … (same as initiating)
    ///
    /// Outbound connection sequence (bitcoin core):
    ///
    ///     -> version (we send the first message)
    ///     -> wtxidrelay
    ///     -> sendaddrv2
    ///     <- version
    ///     -> verack
    ///     -> getaddr
    ///     <- verack
    ///     -> sendcmpct
    ///     -> ping
    ///     -> getheaders
    ///     -> feefilter
    ///     <- pong
    ///
    func performExtendedHandshake() async throws {
        guard let satoshi, let halPeer, let hal, let satoshiPeer, let satoshiChain, let halChain else {
            preconditionFailure()
        }

        await hal.connect(satoshiPeer)

        // `messageHS0` means "0th Message from Hal to Satoshi".

        // Hal --(version)->> …
        let messageHS0_version = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS0_version.command == .version)

        // Hal --(wtxidrelay)->> …
        let messageHS1_wtxidrelay = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS1_wtxidrelay.command == .wtxidrelay)

        // Hal --(sendaddrv2)->> …
        let messageHS2_sendaddrv2 = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS2_sendaddrv2.command == .sendaddrv2)

        // … --(version)->> Satoshi
        try await satoshi.processMessage(messageHS0_version, from: halPeer)

        // … --(wtxidrelay)->> Satoshi
        try await satoshi.processMessage(messageHS1_wtxidrelay, from: halPeer)
        var satoshiState = await satoshi.state
        #expect(satoshiState.peers[halPeer]!.witnessRelayPreferenceReceived)

        // … --(sendaddrv2)->> Satoshi
        try await satoshi.processMessage(messageHS2_sendaddrv2, from: halPeer)
        satoshiState = await satoshi.state
        #expect(satoshiState.peers[halPeer]!.v2AddressPreferenceReceived)

        // Satoshi --(version)->> …
        let messageSH0_version = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH0_version.command == .version)

        // Satoshi --(wtxidrelay)->> …
        let messageSH1_wtxidrelay = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH1_wtxidrelay.command == .wtxidrelay)

        // Satoshi --(sendaddrv2)->> …
        let messageSH2_sendaddrv2 = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH2_sendaddrv2.command == .sendaddrv2)

        // Satoshi --(verack)->> …
        let messageSH3_verack = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH3_verack.command == .verack)

        // … --(version)->> Hal
        try await hal.processMessage(messageSH0_version, from: satoshiPeer)
        var halState = await hal.state
        #expect(halState.peers[satoshiPeer]!.version != nil)

        // … --(wtxidrelay)->> Hal
        try await hal.processMessage(messageSH1_wtxidrelay, from: satoshiPeer)
        halState = await hal.state
        #expect(halState.peers[satoshiPeer]!.witnessRelayPreferenceReceived)

        // … --(sendaddrv2)->> Hal
        try await hal.processMessage(messageSH2_sendaddrv2, from: satoshiPeer)
        halState = await hal.state
        #expect(halState.peers[satoshiPeer]!.v2AddressPreferenceReceived)

        // … --(verack)->> Hal
        try await hal.processMessage(messageSH3_verack, from: satoshiPeer)

        // Hal --(verack)->> …
        let messageHS3_verack = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS3_verack.command == .verack)

        // Hal --(sendcmpct)->> …
        let messageHS4_sendcmpct = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS4_sendcmpct.command == .sendcmpct)

        // Hal --(ping)->> …
        let messageHS5_ping = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS5_ping.command == .ping)

        // Hal --(getheaders)->> …
        let messageHS6_getheaders = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS6_getheaders.command == .getheaders)

        let halGetHeaders = try GetHeadersMessage(messageHS6_getheaders.payload)
        #expect(halGetHeaders.locator.count == 1)

        // Hal --(feefilter)->> …
        let messageHS7_feefilter = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS7_feefilter.command == .feefilter)

        let halFeeRate = try FeeFilterMessage(messageHS7_feefilter.payload)
        halState = await hal.state
        // Hal's chain is only its genesis block, so it's in initial block download and advertises the maximum fee rate:
        // it doesn't want transactions yet.
        #expect(await halChain.isInitialBlockDownload)
        #expect(halFeeRate.feeRate == FeeRate(satoshisPerKilovirtualByte: .maxMoney))
        #expect(halState.peers[satoshiPeer]!.versionAckReceived)
        #expect(halState.peers[satoshiPeer]!.handshakeComplete)

        // … --(verack)->> Satoshi
        try await satoshi.processMessage(messageHS3_verack, from: halPeer)

        // Satoshi --(sendcmpct)->> …
        let messageSH4_sendcmpct = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH4_sendcmpct.command == .sendcmpct)

        // Satoshi --(ping)->> …
        let messageSH5_ping = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH5_ping.command == .ping)

        // Satoshi --(getheaders)->> …
        let messageSH6_getheaders = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH6_getheaders.command == .getheaders)

        let satoshiGetHeaders = try GetHeadersMessage(messageSH6_getheaders.payload)
        #expect(satoshiGetHeaders.locator.count == 2)

        // Satoshi --(feefilter)->> …
        let messageSH7_feefilter = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH7_feefilter.command == .feefilter)

        let satoshiFeeRate = try FeeFilterMessage(messageSH7_feefilter.payload)
        satoshiState = await satoshi.state
        // Satoshi has a recent block, so it advertises its minimum relay fee rate.
        #expect(await !satoshiChain.isInitialBlockDownload)
        #expect(satoshiFeeRate.feeRate == FeeRate(satoshisPerKilovirtualByte: 2))
        #expect(satoshiState.peers[halPeer]!.versionAckReceived)
        #expect(satoshiState.peers[halPeer]!.handshakeComplete)

        // … --(sendcmpct)->> Satoshi
        try await satoshi.processMessage(messageHS4_sendcmpct, from: halPeer) // No response expected
        satoshiState = await satoshi.state
        #expect(satoshiState.peers[halPeer]!.compactBlocksVersion == 2)

        // … --(ping)->> Satoshi
        try await satoshi.processMessage(messageHS5_ping, from: halPeer)

        // Satoshi --(pong)->> …
        let messageSH8_pong = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH8_pong.command == .pong)

        // … --(getheaders)->> Satoshi
        try await satoshi.processMessage(messageHS6_getheaders, from: halPeer)

        // Satoshi --(headers)->> …
        let messageSH9_headers = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH9_headers.command == .headers)

        let satoshiHeaders = try HeadersMessage(messageSH9_headers.payload)
        #expect(satoshiHeaders.headers.count == 1)

        // … --(feefilter)->> Satoshi
        try await satoshi.processMessage(messageHS7_feefilter, from: halPeer) // No response expected
        satoshiState = await satoshi.state
        #expect(satoshiState.peers[halPeer]!.feeFilterRate == halFeeRate.feeRate)

        // … --(sendcmpct)->> Hal
        try await hal.processMessage(messageSH4_sendcmpct, from: satoshiPeer) // No response expected
        halState = await hal.state
        #expect(halState.peers[satoshiPeer]!.compactBlocksVersion == 2)

        // … --(ping)->> Hal
        try await hal.processMessage(messageSH5_ping, from: satoshiPeer)

        // Hal --(pong)->> …
        let messageHS7_pong = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS7_pong.command == .pong)

        // … --(getheaders)->> Hal
        try await hal.processMessage(messageSH6_getheaders, from: satoshiPeer)

        // Hal --(headers)->> …
        let messageHS8_headers = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS8_headers.command == .headers)

        let halHeaders = try HeadersMessage(messageHS8_headers.payload)
        #expect(halHeaders.headers.count == 0)

        // … --(feefilter)->> Hal
        try await hal.processMessage(messageSH7_feefilter, from: satoshiPeer) // No response expected
        halState = await hal.state
        #expect(halState.peers[satoshiPeer]!.feeFilterRate == satoshiFeeRate.feeRate)

        // … --(pong)->> Hal
        try await hal.processMessage(messageSH8_pong, from: satoshiPeer) // No response expected

        halState = await hal.state
        #expect(halState.peers[satoshiPeer]!.compactBlocksVersionLocked)
        await #expect(halChain.headerHeight == 0)

        // … --(headers)->> Hal
        try await hal.processMessage(messageSH9_headers, from: satoshiPeer)

        #expect(await halChain.headerHeight == 1)

        // Hal --(sendheaders)->> …
        let messageHS09_sendheaders = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS09_sendheaders.command == .sendheaders)

        // Hal --(getdata)->> …
        let messageHS10_getdata = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS10_getdata.command == .getdata)

        let halGetData = try GetDataMessage(messageHS10_getdata.payload)
        #expect(halGetData.items.count == 1)

        // … --(pong)->> Satoshi
        try await satoshi.processMessage(messageHS7_pong, from: halPeer)

        // No Response
        #expect(await satoshi.popMessage(for: halPeer) == nil)

        satoshiState = await satoshi.state
        #expect(satoshiState.peers[halPeer]!.compactBlocksVersionLocked)

        let satoshiHeightBefore = await satoshiChain.headerHeight

        // … --(headers)->> Satoshi
        try await satoshi.processMessage(messageHS8_headers, from: halPeer)

        let satoshiHeightAfter = await satoshiChain.headerHeight
        #expect(satoshiHeightAfter == satoshiHeightBefore)

        // Satoshi --(sendheaders)->> …
        let messageSH10_sendheaders = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH10_sendheaders.command == .sendheaders)

        // No Response
        #expect(await satoshi.popMessage(for: halPeer) == nil)

        // … --(sendheaders)->> Satoshi
        try await satoshi.processMessage(messageHS09_sendheaders, from: halPeer)

        // No Response
        #expect(await satoshi.popMessage(for: halPeer) == nil)

        // … --(getdata)->> Satoshi
        try await satoshi.processMessage(messageHS10_getdata, from: halPeer)

        // Satoshi --(block)->> …
        let messageSH11_block = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH11_block.command == .block)

        let satoshiBlock = try Block(messageSH11_block.payload)
        #expect(satoshiBlock.txs.count == 1)

        let halBlocksBefore = await halChain.height + 1
        #expect(halBlocksBefore == 1)

        // … --(sendheaders)->> Hal
        try await hal.processMessage(messageSH10_sendheaders, from: satoshiPeer)

        // No Response
        #expect(await hal.popMessage(for: satoshiPeer) == nil)

        // Satoshi --(block)->> Hal
        let blockUpdates = await hal.subscribeToBlocks() // Async channel!
        let task = Task {
            var i = blockUpdates.makeAsyncIterator()
            return await i.next()
        }
        try await hal.processMessage(messageSH11_block, from: satoshiPeer)
        _ = try #require(await task.value)

        let halBlocksAfter = await halChain.height + 1
        #expect(halBlocksAfter == 2)

        // Hal --(feefilter)->> …
        // With a recent block Hal has left initial block download, so it advertises its minimum relay fee rate.
        #expect(await !halChain.isInitialBlockDownload)
        let messageHS12_feefilter = try #require(await hal.popMessage(for: satoshiPeer))
        #expect(messageHS12_feefilter.command == .feefilter)
        #expect(try FeeFilterMessage(messageHS12_feefilter.payload).feeRate == FeeRate(satoshisPerKilovirtualByte: 3))

        // Oftern failing by hal sending a getData message to satoshi.. for a block it already has. This is after recent changes that started using BlockchainService.findNextBlocksToDownload() from the NodeService when receiving blocks
        #expect(await hal.popMessage(for: satoshiPeer) == nil)
    }

    /// Extended handshake.
    @Test("Handshake")
    func handshake() async throws {
        try await performExtendedHandshake()
    }

    /// An exception is thrown as `verack` is received before `version`.
    @Test
    func badInitialMessage() async throws {
        guard let satoshi, let halPeer else { preconditionFailure() }

        let messageHS0_verack = NetworkMessage(.verack, magicBytes: NodeNetwork.regtest.magicBytes)
        await #expect(throws: NodeError.versionMissing) {
            try await satoshi.processMessage(messageHS0_verack, from: halPeer)
        }
    }

    /// An exception is thrown as `verack` is received before `wtxidrelay` and `sendaddrv2`.
    @Test
    func prematureVerAck() async throws {
        guard let satoshi, let halPeer else { preconditionFailure() }

        // … --(version)->> Satoshi
        let messageHS0_version = NetworkMessage(
            .version, payload: VersionMessage(services: [.network, .witness], nonce: 0, startHeight: 0).data,
            magicBytes: NodeNetwork.regtest.magicBytes)

        try await satoshi.processMessage(messageHS0_version, from: halPeer)

        // Satoshi --(version)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(wtxidrelay)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(sendaddrv2)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        let messageHS1_verack = NetworkMessage(.verack, magicBytes: NodeNetwork.regtest.magicBytes)
        await #expect(throws: NodeError.missingWTXIDRelayPreference) {
            try await satoshi.processMessage(messageHS1_verack, from: halPeer)
        }
    }

    /// An exception is thrown as `verack` is received  after `wtxidrelay` but before `sendaddrv2`.
    @Test
    func prematureVerAck2() async throws {
        guard let satoshi, let halPeer else { preconditionFailure() }

        // … --(version)->> Satoshi
        let messageHS0_version = NetworkMessage(
            .version, payload: VersionMessage(services: [.network, .witness], nonce: 0, startHeight: 0).data,
            magicBytes: NodeNetwork.regtest.magicBytes)

        try await satoshi.processMessage(messageHS0_version, from: halPeer)

        // Satoshi --(version)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(wtxidrelay)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(sendaddrv2)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        let messageHS1_wtxidrelay = NetworkMessage(.wtxidrelay, magicBytes: NodeNetwork.regtest.magicBytes)
        try await satoshi.processMessage(messageHS1_wtxidrelay, from: halPeer)

        let messageHS2_verack = NetworkMessage(.verack, magicBytes: NodeNetwork.regtest.magicBytes)
        await #expect(throws: NodeError.missingV2AddrPreference) {
            try await satoshi.processMessage(messageHS2_verack, from: halPeer)
        }
    }

    /// An exception is thrown as `verack` is received  after `sendaddrv2` but before `wtxidrelay`.
    @Test
    func prematureVerAck3() async throws {
        guard let satoshi, let halPeer else { preconditionFailure() }

        // … --(version)->> Satoshi
        let messageHS0_version = NetworkMessage(
            .version, payload: VersionMessage(services: [.network, .witness], nonce: 0, startHeight: 0).data,
            magicBytes: NodeNetwork.regtest.magicBytes)

        try await satoshi.processMessage(messageHS0_version, from: halPeer)

        // Satoshi --(version)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(wtxidrelay)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(sendaddrv2)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        let messageHS1_sendaddrv2 = NetworkMessage(.sendaddrv2, magicBytes: NodeNetwork.regtest.magicBytes)
        try await satoshi.processMessage(messageHS1_sendaddrv2, from: halPeer)

        let messageHS2_verack = NetworkMessage(.verack, magicBytes: NodeNetwork.regtest.magicBytes)
        await #expect(throws: NodeError.missingWTXIDRelayPreference) {
            try await satoshi.processMessage(messageHS2_verack, from: halPeer)
        }
    }

    /// Basic handshake but with `sendaddrv2` received _before_ `wtxidrelay`.
    @Test
    func alternateHandshake() async throws {
        guard let satoshi, let halPeer else { preconditionFailure() }

        // … --(version)->> Satoshi
        let messageHS0_version = NetworkMessage(
            .version, payload: VersionMessage(services: [.network, .witness], nonce: 0, startHeight: 0).data,
            magicBytes: NodeNetwork.regtest.magicBytes)

        try await satoshi.processMessage(messageHS0_version, from: halPeer)

        // Satoshi --(version)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(wtxidrelay)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(sendaddrv2)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        let messageHS1_sendaddrv2 = NetworkMessage(.sendaddrv2, magicBytes: NodeNetwork.regtest.magicBytes)
        try await satoshi.processMessage(messageHS1_sendaddrv2, from: halPeer)

        let messageHS2_wtxidrelay = NetworkMessage(.wtxidrelay, magicBytes: NodeNetwork.regtest.magicBytes)
        try await satoshi.processMessage(messageHS2_wtxidrelay, from: halPeer)

        // Satoshi --(verack)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        let messageHS3_verack = NetworkMessage(.verack, magicBytes: NodeNetwork.regtest.magicBytes)
        try await satoshi.processMessage(messageHS3_verack, from: halPeer)

        // Satoshi --(sendcmpct)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(ping)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))

        // Satoshi --(feefilter)->> …
        _ = try #require(await satoshi.popMessage(for: halPeer))
    }

    /// Checks that a valid `pong` response is produced after receiving `ping`.
    @Test
    func pingPong() async throws {
        try await performExtendedHandshake()

        guard let satoshi, let halPeer, let hal, let satoshiPeer /*, var halOut */ else { preconditionFailure() }

        Task {
            await hal.sendPingTo(satoshiPeer)
        }
        var halOut = await hal.channel(for: satoshiPeer).makeAsyncIterator()
        // Hal --(ping)->> …
        let maybeMessageHS0_ping = await halOut.next()
        let messageHS0_ping = try #require(maybeMessageHS0_ping)
        await Task.yield()
        #expect(messageHS0_ping.command == .ping)

        let ping = try PingMessage(messageHS0_ping.payload)
        var lastPingNonce = await hal.state.peers[satoshiPeer]!.lastPingNonce
        #expect(lastPingNonce != nil)

        // … --(ping)->> Satoshi
        try await satoshi.processMessage(messageHS0_ping, from: halPeer)
        // Satoshi --(pong)->> …
        let messageSH0_pong = try #require(await satoshi.popMessage(for: halPeer))
        #expect(messageSH0_pong.command == .pong)

        let pong = try PongMessage(messageSH0_pong.payload)
        #expect(ping.nonce == pong.nonce)

        // … --(pong)->> Hal
        try await hal.processMessage(messageSH0_pong, from: satoshiPeer) // No response expected

        lastPingNonce = await hal.state.peers[satoshiPeer]!.lastPingNonce
        #expect(lastPingNonce == nil)
    }
}
