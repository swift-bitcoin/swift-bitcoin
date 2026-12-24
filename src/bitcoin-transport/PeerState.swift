package import struct BitcoinBase.Amount
package import struct BitcoinBase.BlockHash
package import struct BitcoinBase.FeeRate
package import struct BitcoinBase.TransactionIdentifier
package import struct BitcoinBlockchain.BlockRef

/// Information about a node's remote peer.
package struct PeerState: Sendable {
    /// For incoming peers, the local IP address. For outgoing peers, the remote IP address.
    package let address: IPv6Address

    package let host: String

    /// For incoming peers, the local TCP port. For outgoing peers, the remote TCP port.
    package let port: Int

    /// Whether this peer has initiated the connection to us.
    package let incoming: Bool

    var outbox = [NetworkMessage]()

    // Information from the version message sent by the peer
    var version = VersionMessage?.none

    /// Whether this peer has sent us a `sendheaders` message.
    ///
    /// BIP130
    var prefersHeaders = false

    /// Whether we have sent this peer a `sendheaders` message.
    /// BIP130
    var allHeadersDownloaded = false

    /// BIP339
    var witnessRelayPreferenceReceived = false

    /// BIP155
    var v2AddressPreferenceReceived = false

    /// Whether we have already sent the version acknowledgment (VERACK) to this peer.
    var versionAckSent = false

    /// Whether we have already received the version acknowledgment (VERACK) from this peer.
    var versionAckReceived = false

    /// BIP152
    var compactBlocksPreferenceSent = false

    /// BIP152
    var highBandwidthCompactBlocks = false

    /// BIP152
    /// We really only support version 2 compact blocks.
    var compactBlocksVersion = Int?.none

    /// BIP152
    var compactBlocksVersionLocked = false

    /// BIP152: Holding pong until our compact block version was sent.
    var pongOnHoldUntilCompactBlocksPreference = PongMessage?.none

    var inTransitBlocks: Set<BlockHash> = []

    /// Headers that could not yet connect to our header chain because its parent was not yet processed.
    var heldHeaders: Set<BlockHash> = []

    // MARK: - Status

    package internal(set) var bestKnownHeader = BlockRef?.none
    package internal(set) var lastCommonBlock = BlockRef?.none
    package internal(set) var reportedHeight = 0
    package internal(set) var lastPingNonce = UInt64?.none
    package private(set) var knownBlocks = [BlockHash]()
    package private(set) var knownTxs = [TransactionIdentifier]()

    var nextPingTask: Task<(), Never>?
    var checkPongTask: Task<(), Never>?

    /// The fee rate the peer asked for in its last BIP133 `feefilter` message, if it sent one.
    ///
    /// ``NodeService`` doesn't announce transactions paying less to the peer. See ``passesFeeFilter(fee:virtualSize:)``.
    package internal(set) var feeFilterRate = FeeRate?.none

    /// The fee rate of the last BIP133 `feefilter` message sent to the peer, if one was sent.
    ///
    /// Bitcoin Core's `Peer::m_fee_filter_sent`.
    package internal(set) var sentFeeFilterRate = FeeRate?.none

    /// Whether a transaction pays at least the peer's ``feeFilterRate``, so it may be announced to the peer.
    ///
    /// As Bitcoin Core, a transaction passes when its fee is at least the filter rate's fee for its virtual size, and
    /// every transaction passes when the peer hasn't sent a `feefilter`.
    ///
    /// - Parameters:
    ///   - fee: The transaction's fee.
    ///   - virtualSize: The transaction's policy virtual size, sigops counted.
    /// - Returns: `true` if the transaction may be announced to the peer.
    package func passesFeeFilter(fee: Amount, virtualSize: Int) -> Bool {
        guard let feeFilterRate else { return true }
        return fee >= feeFilterRate.fee(forVirtualSize: virtualSize)
    }

    var outgoing: Bool { !incoming }

    /// The connection has been established.
    package var handshakeComplete: Bool {
        version != nil && witnessRelayPreferenceReceived && v2AddressPreferenceReceived && versionAckReceived
    }

    mutating func registerKnownBlocks(_ ids: [BlockHash]) {
        let count = knownBlocks.count + ids.count
        if count > maxKnownBlocks {
            knownBlocks.removeFirst(count - maxKnownBlocks)
        }
        knownBlocks += ids
    }

    mutating func registerKnownTxs(_ ids: [TransactionIdentifier]) {
        let count = knownTxs.count + ids.count
        if count > maxKnownTxs {
            knownTxs.removeFirst(count - maxKnownTxs)
        }
        knownTxs += ids
    }
}

private let maxKnownBlocks = Int.max / 2
private let maxKnownTxs = 100
