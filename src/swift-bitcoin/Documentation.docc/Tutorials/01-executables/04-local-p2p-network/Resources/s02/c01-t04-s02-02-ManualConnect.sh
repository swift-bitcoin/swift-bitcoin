# From a bcutil session targeting Node A (RPC port 18443), ask Node A to connect to Node B:
./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 \
    connect --peer-host 127.0.0.1 --peer-port 18445
# Returns the new peer's ID on success.
