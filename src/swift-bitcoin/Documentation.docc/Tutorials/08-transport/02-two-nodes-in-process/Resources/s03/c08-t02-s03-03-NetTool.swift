import ArgumentParser

@main
struct NetTool: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "nettool",
        abstract: "A tool for connecting two in-process Bitcoin nodes over the P2P protocol.",
        subcommands: [
            Handshake.self,
            Sync.self,
        ])
}
