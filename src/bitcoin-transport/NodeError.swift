public import enum BitcoinBlockchain.BlockchainError

/// Why a ``NodeService`` couldn't process a message from a peer.
///
/// Most errors mean the peer broke the protocol, so ``NodeService/processMessage(_:from:)`` throws them for the
/// application to disconnect the peer, as Bitcoin Core does.
public enum NodeError: Error, Equatable, Sendable {
    // MARK: Handshake

    /// The peer sent another message before its `version`.
    case versionMissing

    /// The peer is this node: its `version` has this node's nonce.
    case connectionToSelf

    /// The peer is already connected: its `version` has the nonce of another peer's.
    case repeatConnection

    /// The peer's protocol version is older than this node's or, on a connection this node started, newer.
    case unsupportedVersion

    /// The peer doesn't offer the services this node requires.
    case unsupportedServices

    /// The peer sent `verack` without first sending `wtxidrelay` ([BIP339]), which this node requires.
    ///
    /// [BIP339]: https://github.com/bitcoin/bips/blob/master/bip-0339.mediawiki
    case missingWTXIDRelayPreference

    /// The peer sent `wtxidrelay` after `verack` ([BIP339]).
    ///
    /// [BIP339]: https://github.com/bitcoin/bips/blob/master/bip-0339.mediawiki
    case requestedWTXIDRelayAfterVerack

    /// The peer sent `verack` without first sending `sendaddrv2` ([BIP155]), which this node requires.
    ///
    /// [BIP155]: https://github.com/bitcoin/bips/blob/master/bip-0155.mediawiki
    case missingV2AddrPreference

    /// The peer sent `sendaddrv2` after `verack` ([BIP155]).
    ///
    /// [BIP155]: https://github.com/bitcoin/bips/blob/master/bip-0155.mediawiki
    case requestedV2AddrAfterVerack

    /// The peer doesn't support version 2 of compact blocks ([BIP152]).
    ///
    /// [BIP152]: https://github.com/bitcoin/bips/blob/master/bip-0152.mediawiki
    case unsupportedCompactBlocksVersion

    // MARK: Messages

    /// The message's payload isn't what its command takes, or refers to transactions that aren't there.
    case invalidPayload

    /// The peer's `pong` doesn't answer this node's last `ping`.
    case pingPongMismatch

    /// The peer asked for transactions of a block this node doesn't have.
    case blockNotFound

    /// The blockchain couldn't accept a header or block from the peer: it's invalid, or the blockchain failed to
    /// store it.
    case blockchain(BlockchainError)
}
