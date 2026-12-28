./.build/debug/bcnode start \
    --network regtest \
    --rpc-host 127.0.0.1 \
    --rpc-port 18453 \
    --bind 127.0.0.1:18445 \
    --auto-connect false \
    --data-location in-memory
# Node B listens for P2P on 18445 and serves RPC on 18453.
