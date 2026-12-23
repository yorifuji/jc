import Foundation
import JunctionCore

struct URLHistory: Sendable {
  private static let capacity = 20
  private var storage = [URLHistoryEntry?](repeating: nil, count: capacity)
  private var next = 0
  var isEnabled = true {
    didSet {
      if !isEnabled { clear() }
    }
  }

  var entries: [URLHistoryEntry] {
    // The newest item precedes the next write slot. Keep arrival order even for identical timestamps.
    (1...Self.capacity).compactMap { storage[(next + Self.capacity - $0) % Self.capacity] }
  }

  mutating func record(_ urls: [URL]) {
    guard isEnabled else { return }
    for url in urls where RoutingURL(url) != nil {
      storage[next] = URLHistoryEntry(id: UUID(), url: url, receivedAt: Date())
      next = (next + 1) % Self.capacity
    }
  }

  mutating func clear() {
    storage = Array(repeating: nil, count: Self.capacity)
    next = 0
  }
}
