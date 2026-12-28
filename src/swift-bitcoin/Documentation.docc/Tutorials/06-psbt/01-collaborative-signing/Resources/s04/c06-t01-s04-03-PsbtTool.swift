import ArgumentParser

@main
struct PsbtTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "psbttool",
        abstract: "A tool for the collaborative PSBT workflow: create, sign, combine.",
        subcommands: [
            Create.self,
            Show.self,
            Sign.self,
            Combine.self,
        ])
}
