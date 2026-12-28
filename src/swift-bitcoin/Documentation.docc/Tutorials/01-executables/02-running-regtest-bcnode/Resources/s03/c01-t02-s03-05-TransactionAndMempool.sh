./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    get-transaction f890b6dc947ed78b0152c7762c52a16d143e9989a99de0cb4b95c33671d7706a
# Sample output (IDs and scripts will differ):
# {
#   "id" : "f890b6dc947ed78b0152c7762c52a16d143e9989a99de0cb4b95c33671d7706a",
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

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 get-mempool
# {
#   "size" : 0,
#   "txs" : [
# 
#   ]
# }
