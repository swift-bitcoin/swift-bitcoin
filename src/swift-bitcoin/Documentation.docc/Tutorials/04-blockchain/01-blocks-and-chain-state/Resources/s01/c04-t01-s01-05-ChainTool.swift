import ArgumentParser

@main
struct ChainTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "chaintool",
        abstract: "A tool for exploring Bitcoin blocks, proof-of-work and chain state.",
        subcommands: []
    )
}
