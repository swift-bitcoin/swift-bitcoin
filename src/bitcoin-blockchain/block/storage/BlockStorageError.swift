enum BlockStorageError: Error {
    case dataLocationIssue, missingBlockFiles, corruptedBlockData, invalidFileRef
}
