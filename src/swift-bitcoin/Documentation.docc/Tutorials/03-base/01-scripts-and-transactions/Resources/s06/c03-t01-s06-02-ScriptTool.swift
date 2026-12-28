import ArgumentParser

@main
struct ScriptTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "scripttool",
        abstract: "Explore Bitcoin scripts and transactions with Swift Bitcoin.",
        subcommands: [
            Inspect.self,
            Templates.self,
            Eval.self,
            Spend.self,
            Policy.self,
        ]
    )
}
