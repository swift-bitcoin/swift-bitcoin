import ArgumentParser

@main
struct UnlockTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "unlocktool",
        abstract: "A tool for spending Taproot, multisig and timelocked outputs.",
        subcommands: []
    )
}
