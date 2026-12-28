./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 get-blockchain-info
# (Shows "blocks" : 1 and the best block hash.)

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    get-header 6ceb447328d223aa6e6e52e5860aaf443b7c7c768f989e525fbf7cdda5b451d0
# Sample output (values will differ):
# {
#   "bits" : "207fffff",
#   "chainwork" : "0000000000000000000000000000000000000000000000000000000000000004",
#   "confirmations" : 1,
#   "difficulty" : 4.656542373906925e-10,
#   "height" : 1,
#   "id" : "6ceb447328d223aa6e6e52e5860aaf443b7c7c768f989e525fbf7cdda5b451d0",
#   "medianTime" : 1798469734,
#   "merkleRoot" : "23cfb2af4feb46e0683f6167ba12d36a7c38e904e3a92eb92c435b444a1e0d14",
#   "nonce" : 0,
#   "previous" : "0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206",
#   "status" : "active",
#   "time" : 1798469734,
#   "version" : 536870912,
#   "versionHex" : "20000000"
# }
