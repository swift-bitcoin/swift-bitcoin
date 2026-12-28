import ArgumentParser

@main
struct PolicyTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "policytool",
        abstract: "A tool for compiling spending policies to Miniscript and spending them.",
        subcommands: [
            Compile.self,
            Analyze.self,
            Spend.self,
        ])
}
