./.build/debug/bcutil help node generate-to-address
# OVERVIEW: Mine to a specified address and return the block hashes.
# 
# USAGE: bcutil node generate-to-address [--network <network>] [--signet-challenge <signet-challenge>] [--host <host>] [--port <port>] <blocks> <address> [<max-tries>]
# 
# ARGUMENTS:
#   <blocks>                The number of blocks to generate.
#   <address>               The address to issue the block rewards to.
#   <max-tries>             Maximum number of tries per block. Default: 1000000.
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
