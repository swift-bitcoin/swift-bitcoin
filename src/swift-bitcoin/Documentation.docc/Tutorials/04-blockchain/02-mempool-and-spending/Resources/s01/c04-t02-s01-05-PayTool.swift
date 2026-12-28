import ArgumentParser

@main
struct PayTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "paytool",
        abstract: "A tool for the mine-to-spend arc: maturity, mempool, fees and confirmation.",
        subcommands: []
    )
}
