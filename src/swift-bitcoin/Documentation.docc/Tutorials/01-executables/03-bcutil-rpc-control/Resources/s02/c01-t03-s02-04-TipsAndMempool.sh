./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 get-chain-tips
# Sample output (hash/height will differ):
# [
#   {
#     "branchlen" : 2,
#     "hash" : "6ceb447328d223aa6e6e52e5860aaf443b7c7c768f989e525fbf7cdda5b451d0",
#     "height" : 1,
#     "status" : "active"
#   }
# ]

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 get-mempool
# {
#   "size" : 0,
#   "txs" : [
# 
#   ]
# }
