import ArgumentParser

@main
struct WireTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "wiretool",
        abstract: "A tool for crafting and decoding Bitcoin peer-to-peer wire messages.",
        subcommands: [
            Frame.self,
            Inventory.self,
            Headers.self,
            Decode.self,
        ])
}
