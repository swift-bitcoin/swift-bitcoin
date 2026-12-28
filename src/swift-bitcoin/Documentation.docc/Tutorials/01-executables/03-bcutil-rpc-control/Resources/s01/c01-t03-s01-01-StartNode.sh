./.build/debug/bcnode start \
    --network regtest \
    --rpc-host 127.0.0.1 \
    --rpc-port 18443 \
    --bind 127.0.0.1:18444 \
    --auto-connect false \
    --data-location in-memory
# P2P server accepting incoming connections on 127.0.0.1:18444…
# RPC server accepting incoming connections @ 127.0.0.1:18443…
# (Leave this process running.)
