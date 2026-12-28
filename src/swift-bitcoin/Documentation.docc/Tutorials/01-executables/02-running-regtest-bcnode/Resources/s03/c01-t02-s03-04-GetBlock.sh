BLOCK_HASH=$(./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 get-block-hash 1)
# The command prints a JSON object containing the "hash" field.

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    get-block 68f91f451b34400bed167d86c377427a6c09fd8782a0efebdc25baef8da70d24
# Sample output (values will differ):
# {
#   "bits" : "207fffff",
#   "chainwork" : "0000000000000000000000000000000000000000000000000000000000000004",
#   "confirmations" : 3,
#   "difficulty" : 4.656542373906925e-10,
#   "height" : 1,
#   "id" : "68f91f451b34400bed167d86c377427a6c09fd8782a0efebdc25baef8da70d24",
#   "medianTime" : 1798469305,
#   "merkleRoot" : "f890b6dc947ed78b0152c7762c52a16d143e9989a99de0cb4b95c33671d7706a",
#   "nonce" : 2,
#   "previous" : "0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206",
#   "size" : 248,
#   "strippedsize" : 212,
#   "time" : 1798469305,
#   "transactionCount" : 1,
#   "txs" : [
#     "f890b6dc947ed78b0152c7762c52a16d143e9989a99de0cb4b95c33671d7706a"
#   ],
#   "version" : 536870912,
#   "versionHex" : "20000000",
#   "weight" : 884
# }
