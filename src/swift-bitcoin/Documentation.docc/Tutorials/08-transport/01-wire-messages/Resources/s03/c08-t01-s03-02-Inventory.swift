import ArgumentParser
import BitcoinBase
import BitcoinCrypto
import BitcoinTransport
import Foundation

struct Inventory: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Announce and request the regtest genesis block with inventory messages.")

    func run() throws {
        let magic = NodeNetwork.regtest.magicBytes

        // The regtest genesis block hash, from the earlier tutorials.
        guard let genesisHash = Hash256(try Base16.decode("0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206").reversed()) else {
            throw ValidationError("Invalid hash.")
        }
        let item = InventoryItem(type: .block, hash: genesisHash)

        // A peer announces the block…
        let inv = NetworkMessage(InventoryMessage(items: [item]), magicBytes: magic)
        print("inv:", inv.command.rawValue)
        print("  serialized:", Base16.encode(inv.serialized))

        // …and the other side asks for it.
        let getdata = NetworkMessage(GetDataMessage(items: [item]), magicBytes: magic)
        print("getdata:", getdata.command.rawValue)
        print("  serialized:", Base16.encode(getdata.serialized))

        let decodedInv = try inv.decodedPayload(as: InventoryMessage.self)
        print("  decoded items:", decodedInv?.items.count ?? 0)
        print("  decoded hash:", decodedInv?.items.first?.hash.description ?? "nil")
    }
}
