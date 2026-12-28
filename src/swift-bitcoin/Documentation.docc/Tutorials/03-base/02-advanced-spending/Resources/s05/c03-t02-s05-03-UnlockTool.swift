import ArgumentParser

@main
struct UnlockTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "unlocktool",
        abstract: "A tool for spending Taproot, multisig and timelocked outputs.",
        subcommands: [
            Taproot.self,
            Tapscript.self,
            Multisig.self,
            Timelock.self,
        ])
}
