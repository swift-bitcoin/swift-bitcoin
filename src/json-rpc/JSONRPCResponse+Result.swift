import Foundation

extension JSONRPCResponse {
    package enum Result: Codable, Sendable {
        case
            help(HelpRPC.Result)
        case
            status(StatusRPC.Result)
        case
            stop
        case
            startP2P(StartP2PRPC.Result)
        case
            stopP2P
        case
            connect(ConnectRPC.Result)
        case
            disconnectPeer(DisconnectPeerRPC.Result)
        case
            getBlockHash(GetBlockHashRPC.Result)
        case
            getBlock(GetBlockRPC.Result)
        case
            getHeader(GetHeaderRPC.Result)
        case
            generateToAddress(GenerateToAddressRPC.Result)
        case
            getBlockchainInfo(GetBlockchainInfoRPC.Result)
        case
            getChainTips(GetChainTipsRPC.Result)
        case
            getMempool(GetMempoolRPC.Result)
        case
            getPeerInfo(GetPeerInfoRPC.Result)
        case
            getTransaction(GetTransactionRPC.Result)
        case
            sendTransaction(SendTransactionRPC.Result)
        case
            reindex
        case
            reindexStatus(ReindexStatusRPC.Result)
        case
            reindexStop
    }
}

extension JSONRPCResponse.Result {
    package init(from decoder: any Decoder) throws {
        guard let method = decoder.userInfo[.method] as? String else {
            throw DecodingError.typeMismatch(Self.self, .init(codingPath: decoder.codingPath, debugDescription: ""))
        }
        self =
            switch method {
            case HelpRPC.method: .help(try .init(from: decoder))
            case StatusRPC.method: .status(try .init(from: decoder))
            case StopRPC.method: .stop
            case StartP2PRPC.method: .startP2P(try .init(from: decoder))
            case StopP2PRPC.method: .stopP2P
            case ConnectRPC.method: .connect(try .init(from: decoder))
            case DisconnectPeerRPC.method: .disconnectPeer(try .init(from: decoder))
            case GetBlockHashRPC.method: .getBlockHash(try .init(from: decoder))
            case GetBlockRPC.method: .getBlock(try .init(from: decoder))
            case GetHeaderRPC.method: .getHeader(try .init(from: decoder))
            case GenerateToAddressRPC.method: .generateToAddress(try .init(from: decoder))
            case GetBlockchainInfoRPC.method: .getBlockchainInfo(try .init(from: decoder))
            case GetChainTipsRPC.method: .getChainTips(try .init(from: decoder))
            case GetMempoolRPC.method: .getMempool(try .init(from: decoder))
            case GetPeerInfoRPC.method: .getPeerInfo(try .init(from: decoder))
            case GetTransactionRPC.method: .getTransaction(try .init(from: decoder))
            case SendTransactionRPC.method: .sendTransaction(try .init(from: decoder))
            case ReindexRPC.method: .reindex
            case ReindexStatusRPC.method: .reindexStatus(try .init(from: decoder))
            case ReindexStopRPC.method: .reindexStop
            default:
                throw DecodingError.typeMismatch(Self.self, .init(codingPath: decoder.codingPath, debugDescription: ""))
            }
    }

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .help(let result): try result.encode(to: encoder)
        case .status(let result): try result.encode(to: encoder)
        case .stop: try container.encodeNil()
        case .startP2P(let result): try result.encode(to: encoder)
        case .stopP2P: try container.encodeNil()
        case .connect(let result): try result.encode(to: encoder)
        case .disconnectPeer(let result): try result.encode(to: encoder)
        case .getBlockHash(let result): try result.encode(to: encoder)
        case .getBlock(let result): try result.encode(to: encoder)
        case .getHeader(let result): try result.encode(to: encoder)
        case .generateToAddress(let result): try result.encode(to: encoder)
        case .getBlockchainInfo(let result): try result.encode(to: encoder)
        case .getChainTips(let result): try result.encode(to: encoder)
        case .getMempool(let result): try result.encode(to: encoder)
        case .getPeerInfo(let result): try result.encode(to: encoder)
        case .getTransaction(let result): try result.encode(to: encoder)
        case .sendTransaction(let result): try result.encode(to: encoder)
        case .reindex: try container.encodeNil()
        case .reindexStatus(let result): try result.encode(to: encoder)
        case .reindexStop: try container.encodeNil()
        }
    }
}
