./.build/debug/bcnode start \
    --network regtest \
    --rpc-host 127.0.0.1 \
    --rpc-port 18443 \
    --bind 127.0.0.1:18444 \
    --connect 127.0.0.1:18445 \
    --auto-connect false \
    --data-location in-memory
# Node A listens for P2P on 18444, serves RPC on 18443,
# and connects out to Node B on 127.0.0.1:18445.
