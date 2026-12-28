import ArgumentParser

@main
struct WireTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "wiretool",
        abstract: "A tool for crafting and decoding Bitcoin peer-to-peer wire messages.",
        subcommands: []
    )
}
