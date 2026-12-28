swift run chaintool --help
# OVERVIEW: A tool for exploring Bitcoin blocks, proof-of-work and chain state.
#
# USAGE: chaintool <subcommand>
#
# OPTIONS:
#   -h, --help              Show help information.
#
# SUBCOMMANDS:
#   genesis                 Print facts about the regtest genesis block.
#   mine                    Mine deterministic regtest blocks to a demo address.
#   inspect                 Mine deterministically up to a height and inspect the
#                           block at that height.
#   utxo                    Look up the coinbase UTXO of a mined block and check
#                           its maturity.
#   fork                    Create a competing chain and watch a reorganization
#                           unfold.
#
#   See 'chaintool help <subcommand>' for detailed help.
