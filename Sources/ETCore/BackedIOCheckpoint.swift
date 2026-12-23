import Foundation

package struct BackedReaderCheckpoint: Codable, Equatable, Sendable {
    package let nonce: Data
    package let sequenceNumber: Int64
}

package struct BackedWriterCheckpoint: Codable, Equatable, Sendable {
    package var nonce: Data
    package var sequenceNumber: Int64
    package var serializedBackupPackets: [Data]
}
