import Foundation
import Testing

final class ChromeLauncherTests {
  private let root = URL.temporaryDirectory.appending(component: UUID().uuidString)

  deinit { try? FileManager.default.removeItem(at: root) }

  @Test(arguments: ["Default", "Profile 3"])
  func opensBlankTabInSelectedProfile(directory: String) throws {
    try makeProfile(directory)
    var calls: [[String]] = []
    let launcher = ChromeLauncher(userDataDirectory: root) { calls.append($0) }

    try launcher.openNewTab(in: directory)

    #expect(
      calls == [
        [
          "--user-data-dir=\(root.path(percentEncoded: false))",
          "--profile-directory=\(directory)",
          "about:blank",
        ]
      ])
  }

  @Test
  func refusesProfileRemovedAfterDetection() throws {
    try makeProfile("Profile 3")
    let launcher = ChromeLauncher(userDataDirectory: root) { _ in
      Issue.record("Chrome opened a deleted profile.")
    }
    try FileManager.default.removeItem(at: root.appending(path: "Profile 3/Preferences"))

    #expect(throws: (any Error).self) { try launcher.openNewTab(in: "Profile 3") }
  }

  @Test
  func rejectsDirectoryNamedPreferences() throws {
    let profile = root.appending(path: "Profile 1")
    try FileManager.default.createDirectory(
      at: profile.appending(path: "Preferences"), withIntermediateDirectories: true)
    let launcher = ChromeLauncher(userDataDirectory: root) { _ in
      Issue.record("Chrome opened an invalid profile.")
    }
    #expect(throws: (any Error).self) { try launcher.openNewTab(in: "Profile 1") }
  }

  @Test
  func rejectsProfileDirectoryWithDifferentCase() throws {
    try makeProfile("profile 1")
    let launcher = ChromeLauncher(userDataDirectory: root) { _ in
      Issue.record("Chrome opened a case-mismatched profile.")
    }
    #expect(throws: (any Error).self) { try launcher.openNewTab(in: "Profile 1") }
  }

  @Test
  func forwardsOriginalURLForDispatcher() throws {
    try makeProfile("Profile 3")
    var calls: [[String]] = []
    let launcher = ChromeLauncher(userDataDirectory: root) { calls.append($0) }
    let url = try #require(URL(string: "https://example.com/a%20b?q=1&lang=ja#top"))

    try launcher.open(url, in: "Profile 3")

    #expect(
      calls == [
        [
          "--user-data-dir=\(root.path(percentEncoded: false))",
          "--profile-directory=Profile 3",
          url.absoluteString,
        ]
      ])
  }

  private func makeProfile(_ directory: String) throws {
    let profile = root.appending(component: directory)
    try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
    try Data("{}".utf8).write(to: profile.appending(path: "Preferences"))
  }
}
