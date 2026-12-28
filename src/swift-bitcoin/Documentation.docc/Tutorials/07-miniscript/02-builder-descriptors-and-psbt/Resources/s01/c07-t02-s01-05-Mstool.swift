import ArgumentParser

@main
struct Mstool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mstool",
        abstract: "A tool for the Miniscript builder DSL, descriptors and PSBT spending.",
        subcommands: []
    )
}
