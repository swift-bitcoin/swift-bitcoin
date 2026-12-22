# ``BitcoinPSBT/PartiallySignedTransaction``

## Topics

### Creating a PSBT

- ``init(_:)-(Transaction)``
- ``init(transactionVersion:fallbackLocktime:modifiable:ins:outs:)``

### Reading and writing PSBTs

- ``init(_:)-([UInt8])``
- ``init(base64:)``
- ``base64``
- ``description``
- ``init(parsing:format:)``
- ``countBytes(into:format:)``
- ``encode(into:format:)``

### Reading the transaction

- ``version``
- ``transactionVersion``
- ``locktime``
- ``fallbackLocktime``
- ``unsignedTransaction``
- ``uniqueID``
- ``fee``
- ``Version``

### Updating inputs and outputs

- ``subscript(input:)``
- ``subscript(output:)``
- ``ins``
- ``outs``
- ``Input``
- ``Output``
- ``setSequence(_:ofInput:)``
- ``update(input:with:)``
- ``update(output:with:)``

### Global fields

- ``extendedPublicKeys``
- ``proprietaryFields``
- ``unknownFields``

### Constructing a version 2 PSBT

- ``modifiable``
- ``Modifiable``
- ``appendInput(_:)``
- ``appendOutput(_:)``
- ``removeInput(at:)``
- ``removeOutput(at:)``
- ``disallowModifying(_:)``

### Signing

- ``sign(input:using:allowing:)``
- ``sign(using:allowing:)``
- ``checkForSigning()``
- ``checkForSigning(input:)``

### Combining

- ``combine(with:onConflict:)``
- ``combined(with:onConflict:)``
- ``ConflictResolution``

### Finalizing and extracting

- ``finalize(allowMalleable:)``
- ``finalize(input:allowMalleable:)``
- ``isFinalized``
- ``/BitcoinPSBT/FinalizationError``
- ``extractTransaction()``

### Converting between versions

- ``convert(to:)``
- ``converted(to:)``

### Identifying fields

- ``Field``
- ``KeyType``
- ``UnknownKey``
- ``ProprietaryKey``

### Taproot fields

- ``TapScriptSignatureKey``
- ``TapLeafScript``
- ``TapKeySource``
- ``TapTreeLeaf``
- ``ControlBlock``
- ``TapLeafHash``
- ``TapNodeHash``
