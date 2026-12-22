# ``BitcoinPSBT/PartiallySignedTransaction/Input``

## Topics

### Creating an input

- ``init(outpoint:sequence:requiredTimeLocktime:requiredHeightLocktime:previousTransaction:witnessPreviousOutput:partialSignatures:sighashType:redeemScript:witnessScript:derivationPaths:finalScriptSig:finalScriptWitness:ripemd160Preimages:sha256Preimages:hash160Preimages:hash256Preimages:tapKeySignature:tapScriptSignatures:tapLeafScripts:tapDerivationPaths:tapInternalKey:tapMerkleRoot:proprietaryFields:)``

### The input

- ``outpoint``
- ``sequence``
- ``requiredTimeLocktime``
- ``requiredHeightLocktime``

### What the input spends

- ``previousTransaction``
- ``witnessPreviousOutput``
- ``redeemScript``
- ``witnessScript``
- ``derivationPaths``
- ``sighashType``
- ``SighashType``

### Signatures

- ``partialSignatures``
- ``tapKeySignature``
- ``tapScriptSignatures``

### Taproot

- ``tapInternalKey``
- ``tapMerkleRoot``
- ``tapLeafScripts``
- ``tapDerivationPaths``

### Hash preimages

- ``ripemd160Preimages``
- ``sha256Preimages``
- ``hash160Preimages``
- ``hash256Preimages``

### Finalized input

- ``isFinalized``
- ``finalScriptSig``
- ``finalScriptWitness``

### Other fields

- ``proprietaryFields``
- ``unknownFields``
- ``KeyType``
