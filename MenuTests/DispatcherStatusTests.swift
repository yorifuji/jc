import Foundation
import JunctionCore
import Testing

final class DispatcherStatusTests {
  @Test
  func menuAndDispatcherUseSameBuildConfiguration() throws {
    let products = Bundle(for: DispatcherStatusTests.self).bundleURL.deletingLastPathComponent()
    let menu = try #require(Bundle(url: products.appending(path: "\(AppIdentity.menuName).app")))
    #expect(menu.bundleIdentifier == AppIdentity.menuBundleID)
    #if DEBUG
      #expect(menu.bundleIdentifier == "dev.yorifuji.junction.menu.debug")
      #expect(DispatcherStatus.bundleID == "dev.yorifuji.junction.debug")
      #expect(AppIdentity.dispatcherDisplayName == "Dispatcher Debug")
      #expect(AppIdentity.menuName == "Junction Menu Debug")
    #else
      #expect(menu.bundleIdentifier == "dev.yorifuji.junction.menu")
      #expect(DispatcherStatus.bundleID == "dev.yorifuji.junction")
      #expect(AppIdentity.dispatcherDisplayName == "Dispatcher")
      #expect(AppIdentity.menuName == "Junction Menu")
    #endif
    let config = ConfigurationLoader.standard.fileURL
    #expect(config.deletingLastPathComponent().lastPathComponent == AppIdentity.dispatcherName)
    #expect(config.lastPathComponent == "config.json")
    let backup = ConfigurationLoader.standard.backupURL
    #expect(backup.deletingLastPathComponent() == config.deletingLastPathComponent())
    #expect(backup.lastPathComponent == "config.json.bak")
  }

  @Test
  func parsesVersionAndBuildWhenProcessIDMatches() {
    let result = DispatcherStatus.parseVersionOutput(
      """
      "CFBundleShortVersionString"="0.3.0"
      "CFBundleVersion"="3"
      "pid"=24375
      """,
      expectedPID: 24375
    )

    #expect(result == AppVersion(version: "0.3.0", build: "3"))
  }

  @Test(arguments: [
    "",
    "\"CFBundleShortVersionString\"=\"0.3.0\"\n\"CFBundleVersion\"=\"3\"\n\"pid\"=1",
    "\"CFBundleShortVersionString\"=\"0.3.0\"\n\"pid\"=24375",
    "\"CFBundleVersion\"=\"3\"\n\"pid\"=24375",
    "\"CFBundleShortVersionString\"=\"\"\n\"CFBundleVersion\"=\"3\"\n\"pid\"=24375",
    "\"CFBundleShortVersionString\"=\"0.3.0\"\n\"CFBundleVersion\"=\"3\"\n\"pid\"=abc",
    "\"CFBundleShortVersionString\"=\"0.3.0\n\"CFBundleVersion\"=\"3\"\n\"pid\"=24375",
  ])
  func rejectsMissingMalformedOrMismatchedFields(_ output: String) {
    #expect(DispatcherStatus.parseVersionOutput(output, expectedPID: 24375) == nil)
  }
}
