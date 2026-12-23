import Foundation
import Testing

struct URLHistoryDisplayTests {
  @Test(arguments: [
    (-1, "0s ago"), (59, "59s ago"), (60, "1m ago"), (3599, "59m ago"),
    (3600, "1h ago"), (86399, "23h ago"), (86400, "1d ago"), (172800, "2d ago"),
  ])
  func displaysElapsedTime(seconds: Int, label: String) throws {
    let start = Date(timeIntervalSince1970: 0)
    let url = try #require(URL(string: "https://example.com"))
    let entry = URLHistoryEntry(id: UUID(), url: url, receivedAt: start)
    #expect(entry.elapsed(at: start.addingTimeInterval(TimeInterval(seconds))) == label)
  }
}
