swift run nettool sync
# alice -> bob: version
# alice -> bob: wtxidrelay
# alice -> bob: sendaddrv2
# bob -> alice: version
# bob -> alice: wtxidrelay
# bob -> alice: sendaddrv2
# alice -> bob: verack
# bob -> alice: verack
# alice -> bob: sendcmpct
# alice -> bob: ping
# alice -> bob: getheaders
# alice -> bob: feefilter
# bob -> alice: sendcmpct
# bob -> alice: ping
# alice -> bob: pong
# bob -> alice: getheaders
# alice -> bob: headers
# bob -> alice: feefilter
# bob -> alice: pong
# bob -> alice: headers
# alice -> bob: sendheaders
# alice -> bob: getdata
# bob -> alice: sendheaders
# bob -> alice: block
# bob -> alice: block
# alice -> bob: feefilter
# bob -> alice: block
# Alice height: 3
# Bob height: 3
# Alice tip matches Bob's: true
# Alice still in initial block download: false
