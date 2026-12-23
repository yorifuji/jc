import AppKit
import JunctionCore

enum URLHistoryClient {
  static func request(_ command: HistoryCommand) async throws -> [URLHistoryEntry] {
    guard let app = DispatcherStatus.runningSiblings.first else {
      throw HistoryIPC.Failure.unavailable
    }
    let fd = try HistoryIPC.open(pid: app.processIdentifier, operation: Darwin.connect)
    defer { close(fd) }
    try HistoryIPC.prepare(fd, peer: AppIdentity.dispatcherName)
    let file = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
    try file.write(contentsOf: Data([command.rawValue]))
    guard let data = try file.readToEnd() else { throw HistoryIPC.Failure.unavailable }
    return try JSONDecoder().decode([URLHistoryEntry].self, from: data)
  }
}

extension URLHistoryEntry {
  func elapsed(at now: Date) -> String {
    let seconds = max(0, Int(now.timeIntervalSince(receivedAt)))
    switch seconds {
    case 0..<60: return String(localized: "\(seconds)s ago")
    case 60..<3600: return String(localized: "\(seconds / 60)m ago")
    case 3600..<86400: return String(localized: "\(seconds / 3600)h ago")
    default: return String(localized: "\(seconds / 86400)d ago")
    }
  }
}
