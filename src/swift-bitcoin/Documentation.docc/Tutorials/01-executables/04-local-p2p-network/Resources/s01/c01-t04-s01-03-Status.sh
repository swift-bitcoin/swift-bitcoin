./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 status
# (Node A) Sample output:
# {
#   "p2pClientStatus" : [
#     {
#       "connected" : true,
#       "localPort" : -1,
#       "peerID" : 0,
#       "remoteHost" : "127.0.0.1",
#       "remotePort" : 18445
#     }
#   ],
#   "p2pStatus" : {
#     "activeConnections" : 0,
#     "host" : "127.0.0.1",
#     "listening" : true,
#     "overallConnections" : 0,
#     "port" : 18444,
#     "sessionConnections" : 0
#   },
#   "rpcStatus" : { ... "port" : 18443 ... }
# }

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18453 status
# (Node B) shows "activeConnections" : 1 in p2pStatus and an empty p2pClientStatus list.
