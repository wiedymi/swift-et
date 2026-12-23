import ETCore
import Foundation

/// Opaque reliable-stream state required to resume an ET session in a new process.
///
/// Store this checkpoint alongside the client identifier. Keep the passkey in a
/// credential store and provide it separately when restoring the session.
public struct ETSessionCheckpoint: Codable, Equatable, Sendable {
    package private(set) var reader: BackedReaderCheckpoint
    package private(set) var writer: BackedWriterCheckpoint

    package init(reader: BackedReaderCheckpoint, writer: BackedWriterCheckpoint) {
        self.reader = reader
        self.writer = writer
    }

    /// One ordered change to an existing checkpoint. Contains only stream
    /// positions and the most recent retained ciphertext, never the passkey.
    public struct Update: Codable, Equatable, Sendable {
        fileprivate let reader: BackedReaderCheckpoint
        fileprivate let writer: BackedWriterCheckpoint
        fileprivate let retainedCount: Int

        init(reader: BackedReaderCheckpoint, change: (BackedWriterCheckpoint, Int)) {
            self.reader = reader
            (writer, retainedCount) = change
        }
    }

    /// Restores a saved change. Apply updates exactly once, in their original order.
    public mutating func apply(_ update: Update) throws {
        let (next, overflow) = writer.sequenceNumber.addingReportingOverflow(1)
        let packets = update.writer.serializedBackupPackets
        guard !overflow, next == update.writer.sequenceNumber,
              update.reader.sequenceNumber >= reader.sequenceNumber,
              update.retainedCount >= 0,
              packets.count == min(1, update.retainedCount),
              update.retainedCount - packets.count <= writer.serializedBackupPackets.count else {
            throw ETProtocolError.sequenceNumberOutOfRange
        }

        let keep = update.retainedCount - packets.count
        writer.serializedBackupPackets.removeFirst(writer.serializedBackupPackets.count - keep)
        writer.serializedBackupPackets.append(contentsOf: packets)
        writer.sequenceNumber = next
        writer.nonce = update.writer.nonce
        reader = update.reader
    }
}

/// Optional local persistence for recovery after abrupt process termination.
/// Calls are serialized. Return after storing the change. The connection waits
/// before sending the corresponding packet, including resizes and keepalives.
public protocol ETSessionCheckpointSink: Sendable {
    /// Atomically replace any previous snapshot and updates for this session.
    func save(_ checkpoint: ETSessionCheckpoint) async

    /// Append a single change. Return false to request a new complete snapshot,
    /// for example when compacting a file or after an interrupted write.
    func append(_ update: ETSessionCheckpoint.Update) async -> Bool
}
