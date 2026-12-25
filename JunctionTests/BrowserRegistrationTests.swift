import AppKit
import JunctionCore
import Testing

final class BrowserRegistrationTests {
  private func dispatcherBundle() throws -> Bundle {
    let products = Bundle(for: BrowserRegistrationTests.self).bundleURL.deletingLastPathComponent()
    return try #require(Bundle(url: products.appending(path: "\(AppIdentity.dispatcherName).app")))
  }

  @Test
  func shipsMatchingEnglishAndJapaneseStrings() throws {
    let bundle = try dispatcherBundle()
    func strings(in language: String) throws -> [String: String] {
      let url = try #require(
        bundle.url(
          forResource: "Localizable", withExtension: "strings", subdirectory: nil,
          localization: language))
      #expect(url.deletingLastPathComponent().lastPathComponent == "\(language).lproj")
      let table = try PropertyListSerialization.propertyList(
        from: Data(contentsOf: url), format: nil)
      return try #require(table as? [String: String])
    }

    let english = try strings(in: "en")
    let japanese = try strings(in: "ja")
    #expect(!english.isEmpty)
    #expect(english.keys == japanese.keys)
    #expect(english["Close"] != japanese["Close"])
  }

  @Test @MainActor
  func launchesAsBackgroundAgent() async throws {
    let bundle = try dispatcherBundle()
    #expect(bundle.bundleIdentifier == AppIdentity.dispatcherBundleID)
    #if DEBUG
      #expect(bundle.bundleIdentifier == "dev.yorifuji.junction.debug")
      #expect(AppIdentity.dispatcherName == "Junction Debug")
    #else
      #expect(bundle.bundleIdentifier == "dev.yorifuji.junction")
      #expect(AppIdentity.dispatcherName == "Junction")
    #endif
    #expect(
      bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        == AppIdentity.dispatcherName)
    #expect(bundle.object(forInfoDictionaryKey: "LSUIElement") as? Bool == true)

    let executable = try #require(bundle.executableURL)
    let process = Process()
    process.executableURL = executable
    // Launching directly in this test should leave the configuration file hidden in Finder.
    let home = URL.temporaryDirectory.appending(component: UUID().uuidString)
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    process.environment = ["CFFIXED_USER_HOME": home.path]
    try process.run()
    defer {
      if process.isRunning { process.terminate() }
      process.waitUntilExit()
      // SIGTERM bypasses applicationWillTerminate, so clean up the test process’s socket here.
      unlink(HistoryIPC.path(for: process.processIdentifier))
    }

    // The initial configuration may be created after isFinishedLaunching becomes true.
    let support = home.appending(path: "Library/Application Support")
    let config = support.appending(path: "\(AppIdentity.dispatcherName)/config.json")
    let deadline = ContinuousClock.now + .seconds(5)
    while process.isRunning && ContinuousClock.now < deadline {
      if let app = NSRunningApplication(processIdentifier: process.processIdentifier),
        app.isFinishedLaunching, FileManager.default.fileExists(atPath: config.path)
      {
        #expect(app.activationPolicy == .accessory)
        #if DEBUG
          let release = support.appending(path: "Junction/config.json")
          #expect(!FileManager.default.fileExists(atPath: release.path))
        #endif
        return
      }
      try await Task.sleep(for: .milliseconds(20))
    }
    Issue.record("Junction did not launch and create the initial configuration.")
  }

  @Test
  func declaresBrowserSchemesAndHTMLSupport() throws {
    let bundle = try dispatcherBundle()
    let info = try #require(bundle.infoDictionary)
    let urlTypes = try #require(info["CFBundleURLTypes"] as? [[String: Any]])
    let schemes = urlTypes.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    #expect(schemes.contains("http"))
    #expect(schemes.contains("https"))

    let documents = try #require(info["CFBundleDocumentTypes"] as? [[String: Any]])
    let types = documents.filter { $0["CFBundleTypeRole"] as? String == "Viewer" }
      .flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
    #expect(types.contains("public.html"))
    #expect(types.contains("public.xhtml"))
  }
}
