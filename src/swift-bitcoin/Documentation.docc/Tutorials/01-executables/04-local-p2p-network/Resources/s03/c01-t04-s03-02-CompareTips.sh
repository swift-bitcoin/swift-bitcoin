./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 get-blockchain-info
./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18453 get-blockchain-info
# Both responses show the same "bestBlockHash", "blocks" : 1, and "headers" : 1.
# (Times and hashes in your run will differ.)
