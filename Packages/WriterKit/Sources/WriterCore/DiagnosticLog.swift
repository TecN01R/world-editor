import Foundation

/// The app's one diagnostic log, `candidates.log` in Documents, pulled off the phone to check
/// what no screen shows (CLAUDE.md: the companion's engine is checked by its tests and the
/// phone's log): the model's loads, what it read and how fast, filing's counts, errors by kind,
/// the memory left, and the main thread's stalls.
///
/// Never his words, nor the companion's: a line is a fixed name and its parts (`Part`), each a
/// fixed name with a number or a fixed word, so nothing he wrote can reach it in the build on
/// his phone. Free text only in a debug build (`words`). (Before, the log took any text, in
/// every build: whole replies, the words filing placed, his searches.)
///
/// One writer, in order, with the file kept open; past `limit` bytes the log starts again, the
/// last one kept beside it as `candidates.1.log`.
public final class DiagnosticLog: @unchecked Sendable {
    /// The app's, in its Documents folder.
    public static let shared = DiagnosticLog(
        directory: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])

    /// One part of a line: a fixed name and a number, a fixed word, or an error's kind.
    public struct Part: Sendable {
        let text: String

        public static func count(_ name: StaticString, _ value: Int) -> Part {
            Part(text: "\(name) \(value)")
        }

        public static func seconds(_ name: StaticString, _ value: Duration) -> Part {
            let (seconds, attoseconds) = value.components
            return .seconds(name, Double(seconds) + Double(attoseconds) / 1e18)
        }

        public static func seconds(_ name: StaticString, _ value: Double) -> Part {
            Part(text: String(format: "\(name) %.2f s", value))
        }

        public static func milliseconds(_ name: StaticString, _ value: Double) -> Part {
            Part(text: String(format: "\(name) %.0f ms", value))
        }

        public static func gigabytes(_ name: StaticString, _ bytes: some BinaryInteger) -> Part {
            Part(text: String(format: "\(name) %.2f GB", Double(bytes) / 1e9))
        }

        public static func perSecond(_ name: StaticString, _ value: Double) -> Part {
            Part(text: String(format: "\(name) %.1f a second", value))
        }

        public static func average(_ name: StaticString, _ value: Double) -> Part {
            Part(text: String(format: "\(name) %.1f", value))
        }

        public static func word(_ name: StaticString, _ value: StaticString) -> Part {
            Part(text: "\(name) \(value)")
        }

        public static func flag(_ name: StaticString, _ value: Bool) -> Part {
            Part(text: "\(name) \(value ? "yes" : "no")")
        }

        /// An error by its kind and code, never its message, which may hold his words.
        public static func error(_ error: any Error) -> Part {
            Part(text: "error \(type(of: error)) \((error as NSError).code)")
        }
    }

    private let file: URL
    private let last: URL
    private let limit: Int
    private let queue = DispatchQueue(label: "diagnostic-log")
    /// The open file and how long it is: only on `queue`.
    private var handle: FileHandle?
    private var length = 0

    public init(directory: URL, limit: Int = 1_000_000) {
        file = directory.appendingPathComponent("candidates.log")
        last = directory.appendingPathComponent("candidates.1.log")
        self.limit = limit
    }

    /// One line: the time of day, `event`, and its parts.
    public func note(_ event: StaticString, _ parts: Part...) { note(event, parts) }

    public func note(_ event: StaticString, _ parts: [Part]) {
        let line = ([event.description] + parts.map(\.text)).joined(separator: ", ")
        let now = Date()
        queue.async { self.write(now, line) }
    }

    /// A line of free text, written only in a debug build: in the build on his phone, nothing.
    public func words(_ event: StaticString, _ text: @autoclosure () -> String) {
        #if DEBUG
        let line = "\(event) " + text().replacingOccurrences(of: "\n", with: " ")
        let now = Date()
        queue.async { self.write(now, line) }
        #endif
    }

    /// Returns once every line asked for so far is in the file.
    public func flush() {
        queue.sync {}
    }

    // MARK: Writing, on `queue`

    private func write(_ time: Date, _ line: String) {
        let data = Data((Self.stamp(time) + line + "\n").utf8)
        if handle == nil { open() }
        if length > 0, length + data.count > limit { startAgain() }
        guard let handle else { return }
        do {
            try handle.write(contentsOf: data)
            length += data.count
        } catch {
            self.handle = nil   // tried again at the next line
        }
    }

    private func open() {
        let files = FileManager.default
        if !files.fileExists(atPath: file.path) { files.createFile(atPath: file.path, contents: nil) }
        handle = try? FileHandle(forWritingTo: file)
        length = Int((try? handle?.seekToEnd()) ?? 0)
    }

    /// Past the limit: the log so far kept as the last one, and a new one begun.
    private func startAgain() {
        try? handle?.close()
        handle = nil
        let files = FileManager.default
        try? files.removeItem(at: last)
        try? files.moveItem(at: file, to: last)
        open()
    }

    private static func stamp(_ time: Date) -> String {
        let at = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: time)
        return String(format: "%02ld:%02ld:%02ld.%03ld ", at.hour ?? 0, at.minute ?? 0, at.second ?? 0,
                      (at.nanosecond ?? 0) / 1_000_000)
    }
}
