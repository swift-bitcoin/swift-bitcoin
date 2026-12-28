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
    }
}
