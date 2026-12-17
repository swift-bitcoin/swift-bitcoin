import ArgumentParser

extension NodeConfig {
    enum ParseError: Error {
        case locateDirectory(String)
        case readDirectory(String)
        case notDirectory(String)
        case internalResourceUnavailable
    }
}

extension ValidationError {
    init(_ error: NodeConfig.ParseError) {
        self =
            switch error {
            case .locateDirectory(let location):
                ValidationError("Could not locate directory/file at \"\(location)\"")
            case .readDirectory(let location):
                ValidationError("Issue retrieving directory/file information at \"\(location)\"")
            case .notDirectory(let location):
                ValidationError("Found regular file instead of directory at \"\(location)\".")
            case .internalResourceUnavailable:
                ValidationError("Unable to read internal resource file contents.")
            }
    }
}
