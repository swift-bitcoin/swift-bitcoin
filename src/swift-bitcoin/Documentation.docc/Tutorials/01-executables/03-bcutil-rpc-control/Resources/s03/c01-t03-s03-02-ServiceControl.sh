# Toggle P2P listening on a running node:
./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 stop-p2p
./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 start-p2p

# Submit a hex-encoded raw transaction (for example, one built with bcutil
# create-transaction / sign-transaction as in the offline tutorial):
# ./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 send-transaction <hex-transaction>
