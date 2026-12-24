/// An error that occurs during the decoding of a binary value.
package enum BinaryDecodingError: Error, Equatable {
    /// Attempt to consume more data than it is available.
    case outOfRange

    /// The explicitly set limit was exceeded.
    case limitExceeded

    /// Invalid magic number
    case invalidMessageStart

    /// Invalid enum case
    case invalidEnumCase

    case arrayElementError

    case invalidData(String)

    /// A compact size written in more bytes than its value needs, which Bitcoin Core rejects.
    case nonCanonicalCompactSize
}
