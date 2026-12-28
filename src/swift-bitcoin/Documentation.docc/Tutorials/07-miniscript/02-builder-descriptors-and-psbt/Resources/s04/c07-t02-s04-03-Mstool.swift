import ArgumentParser

@main
struct Mstool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mstool",
        abstract: "A tool for the Miniscript builder DSL, descriptors and PSBT spending.",
        subcommands: [
            Build.self,
            Describe.self,
            Spend.self,
        ])
}
