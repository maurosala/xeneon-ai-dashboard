import Foundation

/// Accumulates the results of one ingestion pass: events, non-fatal errors and how many sources were read.
struct IngestionPass {
    var events: [SessionEvent] = []
    var errors: [String] = []
    var readCount = 0

    /// Runs one source read. Events it appended before failing are kept (their offsets are already stored).
    mutating func collect(_ source: URL, _ read: (inout [SessionEvent]) throws -> Void) {
        do {
            try read(&events)
            readCount += 1
        } catch {
            errors.append("\(source.path): \(ErrorText.short(error))")
        }
    }

    var eventsByTimestamp: [SessionEvent] {
        events.enumerated()
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
    }
}
