swift run policytool analyze
# Miniscript: or_d(pk(0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798),and_v(v:pkh(02c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5),older(144)))
# Script: 67 bytes
# Satisfaction: 3 elements, 108 bytes; stack 4; 9 operations
# Dissatisfaction: impossible
# Sane
# [Bsfmk] or_d
#   [Bondusemk] c:
#     [Kondusemk] pk_k(0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798)
#   [Bnsfmk] and_v
#     [Vnsfmk] v:
#       [Bndusemk] c:
#         [Kndusemk] pk_h(02c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5)
#     [Bzfmk] older(144)
# Lifted policy: or(pk(0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798),and(pk(02c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5),older(144)))
# Minimum keys: 1
# Relative timelocks: [144]
