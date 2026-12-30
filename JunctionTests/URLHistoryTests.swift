import Foundation
import Testing

struct URLHistoryTests {
  @Test
  func keepsTheNewestTwentyLinksInArrivalOrderAcrossBatches() throws {
    var history = URLHistory()
    let urls = try (0..<45).map { try #require(URL(string: "https://example.com/\($0)")) }
    history.record(Array(urls.prefix(35)))
    let retainedIDs = history.entries.prefix(10).map(\.id)
    history.record(Array(urls.suffix(10)))

    #expect(history.entries.map(\.url) == Array(urls.suffix(20).reversed()))
    #expect(history.entries.suffix(10).map(\.id) == retainedIDs)
  }

  @Test
  func clearAllowsHistoryToBeReused() throws {
    var history = URLHistory()
    history.record([try #require(URL(string: "https://example.com/old"))])
    history.clear()
    #expect(history.entries.isEmpty)

    history.record([try #require(URL(string: "https://example.com/new"))])
    #expect(history.entries.map(\.url.path) == ["/new"])
  }

  @Test
  func disablingClearsHistoryAndStopsRecording() throws {
    var history = URLHistory()
    let url = try #require(URL(string: "https://example.com"))
    history.record([url])
    history.isEnabled = false
    history.record([url])
    history.isEnabled = true
    #expect(history.entries.isEmpty)
    history.record([url])
    #expect(history.entries.map(\.url) == [url])
  }

  @Test
  func preservesOrderAndDuplicatesWithinBatch() throws {
    var history = URLHistory()
    let first = try #require(URL(string: "https://example.com/a"))
    let second = try #require(URL(string: "https://example.com/b"))
    history.record([first, first, second])

    #expect(history.entries.map(\.url.path) == ["/b", "/a", "/a"])
    #expect(Set(history.entries.map(\.id)).count == 3)
  }

  @Test
  func excludesNonWebLinksAndPreservesURLsThroughJSONRoundTrip() throws {
    var history = URLHistory()
    let original = try #require(
      URL(string: "https://user:pass@example.com:8443/a%2Fb?x=1&x=%2B#section"))
    let ftp = try #require(URL(string: "ftp://example.com/file"))
    let local = URL(filePath: "/tmp/document.html")
    let missingHost = try #require(URL(string: "https:/relative"))
    let other = try #require(URL(string: "http://example.org/?video=2"))
    history.record([original, ftp, local, missingHost, other])

    let data = try JSONEncoder().encode(history.entries)
    let received = try JSONDecoder().decode([URLHistoryEntry].self, from: data)
    #expect(received.map(\.url.absoluteString) == [other.absoluteString, original.absoluteString])
  }
}
