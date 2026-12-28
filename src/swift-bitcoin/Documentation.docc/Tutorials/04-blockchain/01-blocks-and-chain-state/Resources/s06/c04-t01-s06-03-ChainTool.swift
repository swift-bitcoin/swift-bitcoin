import ArgumentParser

@main
struct ChainTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "chaintool",
        abstract: "A tool for exploring Bitcoin blocks, proof-of-work and chain state.",
        subcommands: [
            Genesis.self,
            Mine.self,
            Inspect.self,
            Utxo.self,
            Fork.self,
        ])
}
