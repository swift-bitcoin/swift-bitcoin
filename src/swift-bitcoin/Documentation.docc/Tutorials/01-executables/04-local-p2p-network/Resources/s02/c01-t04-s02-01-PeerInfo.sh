./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18443 get-peer-info
# [
#   {
#     "connectionType" : {
#       "outgoing" : {
# 
#       }
#     },
#     "id" : 0
#   }
# ]

./.build/debug/bcutil node -n regtest -h 127.0.0.1 -p 18453 get-peer-info
# [
#   {
#     "connectionType" : {
#       "incoming" : {
# 
#       }
#     },
#     "id" : 0
#   }
# ]
