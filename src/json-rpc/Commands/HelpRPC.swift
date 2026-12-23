/// Lists available RPC commands or shows the help menu for a specific command.
package struct HelpRPC: RPCCommand, Sendable {
    package struct Params: Codable, Sendable {
        package init(command: String?) {
            self.command = command
        }

        package let command: String?
    }

    package typealias Result = [String: String]

    package init(_ params: Params) {
        self.params = params
    }

    package let params: Params

    package static let method = "help"
    package static let params = "[<command>]"
    package static let description = "Lists available RPC commands or displays help for the specified command."
}
