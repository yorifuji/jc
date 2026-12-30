import Foundation
import JunctionCore

struct URLHistory: Sendable {
  private static let capacity = 20
  private(set) var entries: [URLHistoryEntry] = []

  var isEnabled = true {
    didSet {
      if !isEnabled { clear() }
    }
  }

  mutating func record(_ urls: [URL]) {
    guard isEnabled else { return }
    for url in urls where RoutingURL(url) != nil {
      if entries.count == Self.capacity { entries.removeLast() }
      entries.insert(URLHistoryEntry(id: UUID(), url: url, receivedAt: Date()), at: 0)
    }
  }

  mutating func clear() {
    entries.removeAll()
  }
}
