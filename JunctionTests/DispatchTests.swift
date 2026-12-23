import Foundation
import JunctionCore
import Testing

struct DispatchTests {
  @Test
  func dispatchesValidLinksInOrderAndGroupsFailures() throws {
    let config = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "missing.example", profile: "Removed"),
        RoutingRule(pattern: "docs.example/team/*", profile: "Profile 3"),
      ])
    let missing = try #require(URL(string: "https://missing.example/?token=private"))
    let work = try #require(URL(string: "https://docs.example/team/a%20b?q=1#top"))
    let other = try #require(URL(string: "https://docs.example/other"))
    let error = CocoaError(.fileNoSuchFile)
    var opened: [URL] = []
    var profiles: [String] = []

    let message = dispatchLinks([missing, work, missing, other], using: config) { url, profile in
      if profile == "Removed" { throw error }
      opened.append(url)
      profiles.append(profile)
    }

    #expect(opened == [work, other])
    #expect(profiles == ["Profile 3", "Default"])
    #expect(message == "Couldn’t open 2 links.\n\(error.localizedDescription)")
  }

  @Test
  func opensOnlyLocalWebDocumentsAndWebLinks() throws {
    let config = Configuration(defaultProfile: "Default", rules: [])
    let html = URL(filePath: "/tmp/test.html")
    let xhtml = URL(filePath: "/tmp/test.xhtml")
    let ftp = try #require(URL(string: "ftp://example.com"))
    var opened: [URL] = []
    let message = dispatchLinks([html, ftp, xhtml, URL(filePath: "/tmp/test.txt")], using: config) {
      #expect($1 == "Default")
      opened.append($0)
    }
    #expect(message == nil)
    #expect(opened == [html, xhtml])
  }
}
