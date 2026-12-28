swift run chaintool fork
# (The service logs mining progress to stderr; the sample shows stdout only.)
# Chain A height: 3 tip: 61973f31f0cdd4579c18662b1f1d1e2b51d6cbab375bbd9168dbaf330c28523e
# Chain B height: 2 tip: 5552f22b8238dd55bf6b6fcc370a664f691927b2a03cfb64d221b00794d6559d
# After block 1: height=2 tips=["2:active", "1:merkle"]
# After block 2: height=2 tips=["2:active", "2:merkle"]
# After block 3: height=3 tips=["3:active", "2:stale"]
# Chain B tip now: 61973f31f0cdd4579c18662b1f1d1e2b51d6cbab375bbd9168dbaf330c28523e (matches chain A: true )
# After undo: height=2 tips=["3:stale", "2:stale"]
