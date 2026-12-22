# ``BitcoinPSBT/PartiallySignedTransactionError``

## Topics

### Parsing

- ``invalidBase64``
- ``invalidPrefix``
- ``invalidOrMissingGlobalMap``
- ``missingInputMaps``
- ``missingOutputMaps``
- ``extraDataAfterOutputMaps``
- ``duplicateKey``
- ``invalidKey(_:)``
- ``invalidValue(_:)``
- ``hashPreimageMismatch``
- ``unsupportedVersion``
- ``excludedField``
- ``missingUnsignedTransaction``
- ``missingTransactionVersion``
- ``missingInputCount``
- ``missingOutputCount``
- ``missingPreviousTransactionID``
- ``missingOutputIndex``
- ``missingOutputAmount``
- ``missingOutputScript``
- ``invalidRequiredLocktime``

### Creator and constructor

- ``unlockScriptNonEmpty``
- ``witnessNonEmpty``
- ``transactionVersionTooLow``
- ``requiresVersion2``
- ``inputsNotModifiable``
- ``outputsNotModifiable``
- ``locktimeChangesSignedInputs``
- ``sighashSinglePairChanged``
- ``indeterminateLocktime``
- ``requiredLocktimesInV0``

### Updater

- ``descriptorNotDefinite``
- ``descriptorMismatch``

### Signer

- ``missingPreviousOutput``
- ``missingWitnessPreviousOutput``
- ``transactionIDMismatch``
- ``previousTransactionMissingOutput``
- ``witnessPrevoutMismatch``
- ``missingRedeemScript``
- ``wrongRedeemScript``
- ``missingWitnessScript``
- ``wrongWitnessScript``
- ``nonSegwitPreviousOutput``
- ``unsupportedSighashType``
- ``sighashTypeNotAllowed``

### Combiner

- ``combiningDifferentTransactions``
- ``combiningConflictingValues(_:)``

### Extractor

- ``unfinalizedInput(_:)``
