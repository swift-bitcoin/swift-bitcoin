./.build/debug/bcutil node --help
# OVERVIEW: Connects to a runing node and sends it an RPC command.
# 
# Use one of the subcommands to specify which RPC method to call.
# 
# USAGE: bcutil node [--network <network>] [--signet-challenge <signet-challenge>] [--host <host>] [--port <port>] <subcommand>
# 
# OPTIONS:
#   -n, --network <network> The P2P network to connect to. (default: mainnet)
#   --signet-challenge <signet-challenge>
#                           The optional signet challenge as hex string.
#   -h, --host <host>       The hostname or address of the RPC service to connect
#                           to. (default: 0.0.0.0)
#   -p, --port <port>       The server TCP port to connect to. Defaults to
#                           network's default port (8332 for mainnet)
#   --version               Show the version.
#   -h, --help              Show help information.
# 
# SUBCOMMANDS:
#   help                    Lists available RPC commands or displays help for the
#                           specified command.
#   status                  Displays status for all of the node's services.
#   stop                    Stops all services.
#   start-p2p               Starts listening to peer-to-peer connections.
#   stop-p2p                Stops listening to incoming peer-to-peer connections.
#   connect                 Connects to a peer. Returns the new peer's ID if
#                           successful.
#   disconnect-peer         Disconnects peer from node. Returns true if
#                           successful.
#   get-block-hash          Returns hash of block in best-block-chain at height
#                           provided.
#   get-block               Returns information about the specified block.
#   get-header              Returns information about the specified block.
#   generate-to-address     Mine to a specified address and return the block
#                           hashes.
#   get-blockchain-info     Returns an object containing various state info
#                           regarding blockchain processing.
#   get-chain-tips          Return information about all known tips in the block
#                           tree, including the main chain as well as orphaned
#                           branches.
#   get-mempool             Summary of current mempool information including a
#                           list of transaction IDs.
#   get-peer-info           Returns a list of peers along with information about
#                           them.
#   get-transaction         Returns transaction data for the specified
#                           transaction ID.
#   send-transaction        Submits the specified transaction to the node.
#   send-command (default)  Sends an RPC command to a running Swift Bitcoin node.
#   reindex                 Recreates the block index, chain state (coins) and
#                           block undo data files.
#   reindex-status          Returns whether there is currently a re-indexation
#                           process taking place.
#   reindex-stop            Interrupts the running re-indexation process.
# 
#   See 'bcutil help node <subcommand>' for detailed help.
