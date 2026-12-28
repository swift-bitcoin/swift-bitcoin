./.build/debug/bcnode start \
    --network regtest \
    --rpc-host 127.0.0.1 \
    --rpc-port 18443 \
    --bind 127.0.0.1:18444 \
    --auto-connect false \
    --data-location in-memory
# Sample output (timestamps and trace IDs will differ):
# 2026-01-01T12:00:00+0000 info swift-bitcoin: [BitcoinNode] P2P server accepting incoming connections on 127.0.0.1:18444…
# 2026-01-01T12:00:00+0000 info swift-bitcoin: [BitcoinNode] RPC server accepting incoming connections @ 127.0.0.1:18443…
# (The process keeps running in the foreground. Leave this Terminal window open.)
