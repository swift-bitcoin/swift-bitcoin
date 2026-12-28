./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    get-block 6ceb447328d223aa6e6e52e5860aaf443b7c7c768f989e525fbf7cdda5b451d0
# (Returns the full block, including the "txs" array.)

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    get-transaction 23cfb2af4feb46e0683f6167ba12d36a7c38e904e3a92eb92c435b444a1e0d14
# Sample output (values will differ):
# {
#   "id" : "23cfb2af4feb46e0683f6167ba12d36a7c38e904e3a92eb92c435b444a1e0d14",
#   "inputs" : [
#     {
#       "output" : 4294967295,
#       "tx" : "0000000000000000000000000000000000000000000000000000000000000000"
#     }
#   ],
#   "outputs" : [
#     {
#       "amount" : 5000000000,
#       "raw" : "00f2052a010000001600148fd5f1d4d0e13ab6b52425aa1903e27e91966aac",
#       "script" : "00148fd5f1d4d0e13ab6b52425aa1903e27e91966aac"
#     }
#   ],
#   "witnessID" : "0000000000000000000000000000000000000000000000000000000000000000"
# }
