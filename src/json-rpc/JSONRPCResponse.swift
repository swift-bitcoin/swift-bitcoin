package import struct Foundation.UUID

package struct JSONRPCResponse: Codable, Sendable {
    package struct Error: Swift.Error, Codable, Equatable, Sendable {
        package enum ErrorCode: Int, Codable, Sendable {
            case parseError = -32700
            case invalidRequest = -32600
            case methodNotFound = -32601
            case invalidParams = -32602
            case internalError = -32603
            case other = -32000
        }

        package enum CodingKeys: CodingKey {
            case code, message, data
        }

        package init(_ code: ErrorCode, _ message: String) {
            self.code = code
            self.message = message
        }

        package init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            code = try container.decode(ErrorCode.self, forKey: .code)
            message = try container.decode(String.self, forKey: .message)
        }

        package var code: ErrorCode
        package var message: String

        package func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(code, forKey: .code)
            try container.encode(message, forKey: .message)
            try container.encode(Never?.none, forKey: .data)
        }
    }

    package enum CodingKeys: CodingKey {
        case jsonrpc, id, result, error
    }

    package init(id: UUID, result: Result) {
        self.id = id
        self.result = result
        self.error = nil
    }

    package init(id: UUID, error: Error) {
        self.id = id
        self.result = nil
        self.error = error
    }

    package init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let jsonrpc = try container.decode(String.self, forKey: .jsonrpc)
        guard jsonrpc == JSONRPCRequest.jsonRPCVersion else {
            throw DecodingError.typeMismatch(
                Self.self,
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription:
                        "Unsupported JSON-RPC version '\(jsonrpc)'. Only version \(JSONRPCRequest.jsonRPCVersion) is supported."
                ))
        }
        id = try container.decode(UUID.self, forKey: .id)
        result = try container.decodeIfPresent(Result.self, forKey: .result)
        error = try container.decodeIfPresent(Error.self, forKey: .error)
    }

    package let id: UUID
    package let result: Result?
    package var error: Error?

    package func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(JSONRPCRequest.jsonRPCVersion, forKey: .jsonrpc)
        try container.encode(id, forKey: .id)
        try container.encode(result, forKey: .result)
        try container.encode(error, forKey: .error)
    }
}
