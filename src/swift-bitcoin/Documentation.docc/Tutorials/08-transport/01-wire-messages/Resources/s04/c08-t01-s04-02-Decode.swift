import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinTransport
import Foundation

struct Decode: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Decode a wire message from its hexadecimal serialization.")

    @Argument(help: "The message bytes in hexadecimal, starting with the magic bytes.")
    var hex: String

    func run() throws {
        let bytes: [UInt8]
        do {
            bytes = try Base16.decode(hex)
        } catch {
            throw ValidationError("The input is not valid hexadecimal.")
        }
        let message = try NetworkMessage(bytes)
        print("Magic bytes:", String(format: "%08x", message.magicBytes))
        print("Command:", message.command.rawValue)
        print("Payload size:", message.payload.count)
        print("Checksum valid:", message.hasValidChecksum)

        switch message.command {
        case .ping:
            let ping = try message.decodedPayload(as: PingMessage.self)
            print("Ping nonce:", ping?.nonce ?? 0)
        case .pong:
            let pong = try message.decodedPayload(as: PongMessage.self)
            print("Pong nonce:", pong?.nonce ?? 0)
        case .inv:
            let inv = try message.decodedPayload(as: InventoryMessage.self)
            print("Inventory items:", inv?.items.count ?? 0)
            for item in inv?.items ?? [] {
                print("  \(item.type.rawValue) \(item.hash)")
            }
        case .getdata:
            let getdata = try message.decodedPayload(as: GetDataMessage.self)
            print("Requested items:", getdata?.items.count ?? 0)
        case .headers:
            let headers = try message.decodedPayload(as: HeadersMessage.self)
            print("Headers:", headers?.headers.count ?? 0)
            if let header = headers?.headers.first {
                print("  first block ID:", header.id)
            }
        default:
            print("(No payload decoding for this command.)")
        }
    }
}
