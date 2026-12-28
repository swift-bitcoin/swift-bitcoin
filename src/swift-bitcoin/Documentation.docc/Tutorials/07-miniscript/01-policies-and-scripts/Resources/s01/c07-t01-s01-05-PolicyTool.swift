import ArgumentParser

@main
struct PolicyTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "policytool",
        abstract: "A tool for compiling spending policies to Miniscript and spending them.",
        subcommands: []
    )
}
