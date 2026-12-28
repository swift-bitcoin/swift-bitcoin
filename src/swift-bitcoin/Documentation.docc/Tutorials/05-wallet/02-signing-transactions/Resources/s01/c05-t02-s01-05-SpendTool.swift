import ArgumentParser

@main
struct SpendTool: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "spendtool",
        abstract: "A tool for signing transactions with BitcoinWallet's TransactionSigner.",
        subcommands: []
    )
}
